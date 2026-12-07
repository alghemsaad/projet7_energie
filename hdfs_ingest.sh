#!/usr/bin/env bash
set -e

hdfs dfsadmin -safemode leave || true
hdfs dfs -mkdir -p /data/energie/raw
hdfs dfs -put -f ~/projet7_energie/household_power_consumption.txt /data/energie/raw/
hdfs dfs -ls -h /data/energie/raw
