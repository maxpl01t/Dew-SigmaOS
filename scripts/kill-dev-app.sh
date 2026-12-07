#!/bin/zsh
# Kills ONLY Dew builds launched from THIS checkout/worktree (its own build/DerivedData).
# Never touches an installed app or another checkout's builds.
ROOT="${0:A:h:h}"
pids=($(ps -axo pid=,command= | awk -v root="$ROOT/build/DerivedData/" 'index($0, root) && /Dew\.app\/Contents\// && !/awk/ {print $1}'))
if (( ${#pids} )); then kill ${pids} 2>/dev/null; sleep 0.5; kill -9 ${pids} 2>/dev/null; fi
echo "killed ${#pids} dev process(es) under $ROOT"
