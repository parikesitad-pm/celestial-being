import re
import sys

import dbus


def save_password(action, ssid, uuid, password):
    bus = dbus.SystemBus()
    service = "org.freedesktop.NetworkManager"
    settings_api = service + ".Settings"
    settings = dbus.Interface(bus.get_object(service, "/org/freedesktop/NetworkManager/Settings"), settings_api)
    security_key = "802-11-wireless-security"
    if action == "create":
        profile = dbus.Dictionary({
            "connection": {"id": ssid, "uuid": uuid, "type": "802-11-wireless", "autoconnect": False},
            "802-11-wireless": {"ssid": dbus.ByteArray(ssid.encode()), "mode": "ap", "band": "bg"},
            security_key: {"key-mgmt": "wpa-psk", "proto": dbus.Array(["rsn"], signature="s"), "psk": password},
            "ipv4": {"method": "shared"},
            "ipv6": {"method": "disabled"},
        }, signature="sa{sv}")
        settings.AddConnection(profile, timeout=20)
    elif action == "update":
        path = settings.GetConnectionByUuid(uuid)
        connection = dbus.Interface(bus.get_object(service, path), settings_api + ".Connection")
        profile = connection.GetSettings()
        profile["connection"]["id"] = ssid
        profile["802-11-wireless"]["ssid"] = dbus.ByteArray(ssid.encode())
        if password:
            profile[security_key]["psk"] = password
        else:
            secrets = connection.GetSecrets(security_key)
            profile[security_key]["psk"] = secrets[security_key]["psk"]
        connection.Update(profile, timeout=20)
    else:
        raise ValueError("Unknown profile operation")


if __name__ == "__main__":
    secret = sys.stdin.buffer.readline(65).removesuffix(b"\n")
    if not 1 <= len(sys.argv[2].encode()) <= 32:
        sys.exit(1)
    if not (re.fullmatch(rb"[ -~]{8,63}|[0-9a-fA-F]{64}", secret) or (sys.argv[1] == "update" and not secret)):
        sys.exit(1)
    try:
        save_password(*sys.argv[1:], secret.decode("ascii"))
    except dbus.DBusException:
        sys.exit(1)
