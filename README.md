# Projet 7 — Prévision de consommation énergétique (HDFS & Hive)

Pipeline Big Data d'ingestion, de nettoyage et d'agrégation horaire de données de consommation électrique domestique sur **Apache Hadoop (HDFS / YARN)** et **Apache Hive**.

---

## 1. Environnement technique

| Composant | Version / Configuration |
| :--- | :--- |
| **Système d'exploitation** | Ubuntu (VM ARM64) |
| **Java** | OpenJDK 8 (`/usr/lib/jvm/java-8-openjdk-arm64`) |
| **Apache Hadoop** | `3.3.6` (HDFS + YARN / MapReduce) |
| **Apache Hive** | `3.1.3` (moteur d'exécution MapReduce) |
| **Jeu de données** | `household_power_consumption.txt` (~126,8 Mo, **2 075 259** enregistrements) |

---

## 2. Structure du projet

```text
projet7_energie/
├── README.md                        # Documentation du projet
├── .gitignore                       # Exclusions (*.txt, *.csv, __pycache__, .DS_Store)
├── hdfs_ingest.sh                   # Script d'ingestion du fichier brut dans HDFS
├── hive_pipeline.sql                # Pipeline HiveQL (DB, table externe, table ORC partitionnée)
└── household_power_consumption.txt  # Dataset source brut (non versionné, séparateur ';')
```

---

## 3. Architecture et flux de données

```mermaid
flowchart LR
    A["Fichier local<br/>household_power_consumption.txt (126.8 Mo)"] -->|hdfs_ingest.sh| B["HDFS Raw<br/>/data/energie/raw"]
    B -->|LOCATION| C["Hive External Table<br/>energie_db.conso_brute_ext (TEXTFILE)"]
    C -->|Nettoyage + Agrégation horaire + Partitionnement dynamique| D["Hive Managed Table<br/>energie_db.conso_horaire_orc (ORC)"]
```

- **Stockage HDFS brut (`/data/energie/raw`)** : héberge le fichier CSV/TXT délimité par `;` (`Date;Time;Global_active_power;Global_reactive_power;Voltage;Global_intensity;Sub_metering_1;Sub_metering_2;Sub_metering_3`).
- **Table externe Hive (`energie_db.conso_brute_ext`)** :
  - Format `TEXTFILE`, séparateur `;`, en-tête ignoré (`"skip.header.line.count"="1"`).
  - Colonnes typées en `STRING` pour lire les données brutes sans erreur de parsing et préserver le découplage avec HDFS.
- **Table managée Hive ORC (`energie_db.conso_horaire_orc`)** :
  - Stockée au format colonnaire **ORC** dans `/user/hive/warehouse/energie_db.db/conso_horaire_orc`.
  - Partitionnée dynamiquement par `(annee INT, mois INT)`.
  - Filtre les valeurs manquantes ou invalides (`NULL`, `''`, `'?'`) et agrège les mesures à l'heure (`dt_heure`, `conso_moy_kw`, `conso_max_kw`, `tension_moy`, `sub_1_total`, `sub_2_total`, `sub_3_total`).

---

## 4. Guide d'exécution

### Étape 1 — Démarrer HDFS et YARN

Charger l'environnement, démarrer les démons Hadoop puis vérifier les processus Java avec `jps` :

```bash
source ~/.bashrc
start-dfs.sh
start-yarn.sh
jps
```

Processus attendus :
- `NameNode`
- `DataNode`
- `SecondaryNameNode`
- `ResourceManager`
- `NodeManager`
- `Jps`

### Étape 2 — Ingérer le jeu de données dans HDFS

Exécuter le script [hdfs_ingest.sh](./hdfs_ingest.sh) (ou lancer les commandes manuellement) :

```bash
chmod +x hdfs_ingest.sh
./hdfs_ingest.sh
```

Ce script effectue les actions suivantes :
1. Sortie du mode sans échec HDFS (`hdfs dfsadmin -safemode leave`).
2. Création du répertoire HDFS `/data/energie/raw`.
3. Copie du fichier `~/projet7_energie/household_power_consumption.txt` vers `/data/energie/raw/`.
4. Vérification via `hdfs dfs -ls -h /data/energie/raw` (`126.8 M`).

### Étape 3 — Configurer Java 8 et exécuter le pipeline Hive

Hive 3.1.3 requiert Java 8 :

```bash
export JAVA_HOME=/usr/lib/jvm/java-8-openjdk-arm64
export PATH=$JAVA_HOME/bin:$PATH
```

Lancer ensuite l'intégralité du pipeline via [hive_pipeline.sql](./hive_pipeline.sql) :

```bash
hive -f hive_pipeline.sql
```

> [!NOTE]
> Le script active le partitionnement dynamique (`hive.exec.dynamic.partition=true` et `hive.exec.dynamic.partition.mode=nonstrict`), convertit les dates `dd/MM/yyyy` en `TIMESTAMP` horaire (`yyyy-MM-dd HH:00:00`) et alimente automatiquement les partitions `(annee, mois)`.

---

## 5. Vérifications et résultats observés

Une fois dans le shell `hive>`, les requêtes de contrôle suivantes confirment le bon déroulement du pipeline :

- **Aperçu des données brutes** :
  ```sql
  USE energie_db;
  SELECT * FROM conso_brute_ext LIMIT 5;
  ```
- **Comptage total des lignes brutes** :
  ```sql
  SELECT COUNT(*) FROM conso_brute_ext;
  -- Résultat : 2075259 lignes (~17,4 s)
  ```
- **Inspection de la table ORC** :
  ```sql
  DESCRIBE FORMATTED conso_horaire_orc;
  -- Table Type : MANAGED_TABLE
  -- Location   : hdfs://localhost:9000/user/hive/warehouse/energie_db.db/conso_horaire_orc
  -- Partitions : annee (int), mois (int)
  ```
- **Liste des partitions générées** (job MapReduce terminé en ~49,7 s) :
  ```sql
  SHOW PARTITIONS conso_horaire_orc;
  -- annee=2006/mois=12, annee=2007/mois=1..12, annee=2008/mois=1..12, annee=2009/mois=1..12, annee=2010/...
  ```

---

## 6. Monitoring via les interfaces Web

| Interface | URL | État observé |
| :--- | :--- | :--- |
| **HDFS NameNode (Overview)** | `http://localhost:9870/dfshealth.html#tab-overview` | SafeMode OFF, `Live Nodes: 1`, capacité `61.66 GB`, `136.33 MB` utilisés (`0.22%`), `205` fichiers/dossiers et `105` blocs. |
| **HDFS NameNode (DataNodes)** | `http://localhost:9870/dfshealth.html#tab-datanode` | Nœud `/default-rack/saad:9866` (`127.0.0.1:9866`) en service, `85` blocs, Hadoop `3.3.6`. |
| **YARN ResourceManager** | `http://localhost:8088/cluster` | `1` nœud actif, `Capacity Scheduler` (queue `recherche`), 5 applications `MAPREDUCE` (`SELECT COUNT(*)`, `INSERT OVERWRITE TABLE conso_horaire_orc...`) au statut `FINISHED / SUCCEEDED`. |

# projet7_energie
