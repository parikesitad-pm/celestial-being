import json
from pathlib import Path
import re
import subprocess
import sys
import time


def read_command(*args):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=2, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return None


interface = sys.argv[1]
if not re.fullmatch(r"[a-zA-Z0-9_.-]+", interface):
    sys.exit(1)

addresses = json.loads(read_command("ip", "-j", "-4", "address", "show", "dev", interface) or "[]")
gateway = next((addr["local"] for link in addresses for addr in link["addr_info"]), "")
routes = json.loads(read_command("ip", "-j", "-4", "route", "get", "1.1.1.1") or "[]")
neighbors = json.loads(read_command("ip", "-j", "-4", "neigh", "show", "dev", interface) or "[]")
clients = {
    row["lladdr"].lower(): {"ip": row["dst"], "name": ""}
    for row in neighbors if "lladdr" in row and not {"FAILED", "INCOMPLETE"}.intersection(row["state"])
}

try:
    leases = Path(f"/var/lib/NetworkManager/dnsmasq-{interface}.leases").read_text().splitlines()
except OSError:
    leases = []

for lease in leases:
    fields = lease.split()
    if len(fields) < 5:
        continue
    expires, mac, ip, name, _ = fields
    if expires.isdecimal() and (int(expires) == 0 or int(expires) > time.time()):
        clients[mac.lower()] = {"ip": ip, "name": "" if name == "*" else name}

stations = read_command("iw", "dev", interface, "station", "dump")
connected = re.findall(r"^Station ([0-9a-f:]{17})(?:\s|$)", stations or "", re.MULTILINE | re.IGNORECASE)
verified = stations is not None and (not stations.strip() or bool(connected))
macs = [mac.lower() for mac in connected] if verified else sorted(clients)
# Arch may restrict the lease directory while allowing the user to read DHCP events.
unnamed = {mac for mac in macs if clients.get(mac, {}).get("ip") and not clients[mac]["name"]}
if unnamed:
    events = read_command("journalctl", "-b", "-t", "dnsmasq-dhcp", "-n", "128", "-o", "cat", "--no-pager")
    for line in reversed((events or "").splitlines()):
        fields = line.split()
        if len(fields) < 3 or fields[0] != f"DHCPACK({interface})":
            continue
        ip, mac = fields[1], fields[2].lower()
        if mac in unnamed and clients[mac]["ip"] == ip:
            if len(fields) >= 4 and fields[3] != "*":
                clients[mac]["name"] = fields[3]
            unnamed.remove(mac)
            if not unnamed:
                break

print(json.dumps({
    "gateway": gateway,
    "uplink": routes[0].get("dev", "") if routes else "",
    "verified": verified,
    "clients": [{"mac": mac, **clients.get(mac, {"ip": "", "name": ""})} for mac in macs],
}))
