# Tethering troubleshooting — By Codex

Open Bridge with Super+C or Super+K. The Tethering tile below Wi-Fi and Bluetooth turns yellow when NetworkManager reports the hotspot active. Open it to choose the broadcasting adapter, set the SSID and password, or inspect connected devices. With the password field empty, **Show password** reveals the saved credential. Run `mywifi` in fish or zsh to see the QR code on the laptop.

For internet sharing, use Ethernet or a second Wi-Fi adapter as the upstream connection. Shared IPv4 uses dnsmasq and a firewall backend supported by NetworkManager. The client list uses iw, and saving settings uses python-dbus. Install missing dependencies as needed.

## Phone sees the hotspot but cannot join

Start this log before tapping Connect on the phone.

```sh
journalctl -f -u NetworkManager -u wpa_supplicant
```

- **Authentication fails.** Forget the network on the phone and scan the current QR with `mywifi`. An `AP-STA-POSSIBLE-PSK-MISMATCH` event points to a credential mismatch.
- **Phone waits for an IP.** Look for `AP-STA-CONNECTED`, then DHCP activity. Check that dnsmasq is installed and the phone uses automatic IP configuration. A `DHCPACK` confirms the laptop issued a lease.
- **Phone has an IP but no internet.** Check internet access on the laptop and the outgoing interface shown in Bridge. Compare it with `ip -4 route get 1.1.1.1`.

If the correct password still fails and the log shows mixed WPA-PSK and SAE, try this temporary WPA2 compatibility test in a terminal. It restarts the hotspot and disconnects its clients. It disables protected management frames for this test. The settings expire when NetworkManager restarts.

```sh
nmcli connection modify --temporary uuid 98464907-3631-42c0-b90e-986bd16c5f4b wifi-sec.pmf disable wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp
nmcli connection up uuid 98464907-3631-42c0-b90e-986bd16c5f4b
```

With two Wi-Fi adapters, activate the hotspot on the intended adapter by adding `ifname INTERFACE` to the second command.

## Identify a connected phone

Bridge shows the hostname supplied by the client in its DHCP lease or a recent DHCP acknowledgement matching the hotspot interface, IP and MAC. A hostname may include the phone model. When absent or generic, choose **Rename** to assign a local label to that MAC. Save an empty label to use the DHCP name again. A new private MAC needs its own label.
