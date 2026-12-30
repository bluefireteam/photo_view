#!/usr/bin/env bash

function run_format() {
  output=$(dart format --set-exit-if-changed --output=none .)
  if [ $? -eq 1 ]; then
    echo "dart format issues on"
    echo $output
    exit 1
  fi
}

cd $1 || exit

run_format
