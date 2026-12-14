"""Print the hotspot's Wi-Fi join code as JSON: {"ssid": ..., "rows": ["0101...", ...]}.

The password goes from NetworkManager to qrencode through pipes only, never argv or disk.
Exit 3 means qrencode is not installed.
"""
import json
import subprocess
import sys


def setting(uuid, field):
    return subprocess.run(
        ["nmcli", "--show-secrets", "--escape", "no", "-g", field, "connection", "show", "uuid", uuid],
        capture_output=True, text=True, check=True,
    ).stdout.rstrip("\n")


def escape(value):
    return "".join("\\" + c if c in r'\;,:"' else c for c in value)


def main():
    uuid = sys.argv[1]
    ssid = setting(uuid, "802-11-wireless.ssid")
    psk = setting(uuid, "802-11-wireless-security.psk")
    payload = f"WIFI:T:WPA;S:{escape(ssid)};P:{escape(psk)};;" if psk else f"WIFI:T:nopass;S:{escape(ssid)};;"
    try:
        art = subprocess.run(
            ["qrencode", "-t", "ASCII", "-m", "0", "-l", "M"],
            input=payload, capture_output=True, text=True, check=True,
        ).stdout
    except FileNotFoundError:
        sys.exit(3)
    lines = [line for line in art.split("\n") if line.strip()]
    size = len(lines)
    rows = ["".join("1" if line.ljust(size * 2)[i] == "#" else "0" for i in range(0, size * 2, 2)) for line in lines]
    print(json.dumps({"ssid": ssid, "rows": rows}))


if __name__ == "__main__":
    main()
