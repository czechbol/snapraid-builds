#!/bin/sh
# Runs inside the image: protects a throwaway array, restores a deleted file, then starts the daemon.
set -eu

work=$(mktemp -d)
daemon_pid=
trap '[ -z "$daemon_pid" ] || kill "$daemon_pid" 2>/dev/null || true' EXIT

cd "$work"
mkdir d1 parity log
head -c 3000000 /dev/urandom > d1/a
head -c 1000000 /dev/urandom > d1/b
cat > snapraid.conf <<EOF
parity $work/parity/snapraid.parity
content $work/content
content $work/d1/.content
data d1 $work/d1/
EOF

engine() { snapraid -c "$work/snapraid.conf" --test-skip-device "$@"; }

snapraid -V
smartctl --version | head -n1
docker --version
curl --version | head -n1

engine sync
cp d1/a a.orig
rm d1/a
engine fix
cmp d1/a a.orig
engine check

cat > snapraidd.conf <<EOF
sys_log_directory = $work/log
net_enabled = 1
net_port = 127.0.0.1:7627
net_acl = +127.0.0.1
net_web_root = /usr/share/snapraidd/commander.zip
EOF

snapraidd --foreground --conf snapraidd.conf --engine-conf snapraid.conf --pidfile "$work/pid" > daemon.log 2>&1 &
daemon_pid=$!

curl -fsS --max-time 5 --retry 30 --retry-delay 1 --retry-connrefused -o /dev/null http://127.0.0.1:7627/
state=$(curl -fsS --max-time 5 http://127.0.0.1:7627/snapraid/v1/state)
if echo "$state" | grep -q "binary was not found"; then
    cat daemon.log
    echo "daemon cannot find the snapraid binary" >&2
    exit 1
fi

echo "smoke test passed"
