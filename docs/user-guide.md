# tNetKit User Guide

*Tiếng Việt: [huong-dan-su-dung.md](huong-dan-su-dung.md)*

**tNetKit** scans your local network to see **which devices are online**: IP address, host name, MAC address, vendor, device
type (router, PC, printer, camera, NAS…) and **open service ports**. Every scan is saved so you can **compare it with the
previous one**: new devices, devices gone, IP changes, port changes. Results export to an **HTML report** you can print or send.

No extra drivers (Npcap, WinPcap) and no administrator rights are needed.

Product page: https://tinsoftware.net/app/tnetkit · Support: tinsoftware89@gmail.com

> ⚠️ **Authorised scope:** only scan networks **you manage** or **have written permission** to test. Scanning other people's
> systems without permission may be illegal. By default tNetKit only scans private ranges and logs every scan (section 9).

## Contents

1. [Install & first run](#1-install--first-run)
2. [Main window](#2-main-window)
3. [Scanning](#3-scanning)
4. [Reading the results](#4-reading-the-results)
5. [Device inventory](#5-device-inventory)
6. [Tools](#6-tools)
7. [History & comparison](#7-history--comparison)
8. [Settings](#8-settings)
9. [Scan scope & audit log](#9-scan-scope--audit-log)
10. [Reports](#10-reports)
11. [Command line](#11-command-line)
12. [Troubleshooting](#12-troubleshooting)
13. [FAQ](#13-faq)

## 1. Install & first run

- **Windows 10/11:** unzip and run `tNetKit.exe`. No installer, no admin rights.
- **Linux:** unzip and run `tNetKit`. ICMP ping (latency, TTL) needs unprivileged ping (`net.ipv4.ping_group_range`); otherwise
  tNetKit falls back to TCP probes.
- Windows Defender or your antivirus may ask on the first scan because the app sends many packets – choose **Allow**.

On first run the **Range** box already holds your network (e.g. `192.168.1.0/24`). Press **SCAN**.

## 2. Main window

- **Header** (right): Language · Text size · Guide (F1) · About · Settings. When an update exists, **Update available** appears first.
- **Scan bar:** **Range**, **Ports**, **SCAN** (press again to stop), **Export report**, **Network adapters**.
- **Tabs:** Scan · Inventory · Tools · History · Settings.
- **Status bar:** status text and progress while scanning.

Shortcuts: **F5** scan · **Esc** stop · **Ctrl+F** filter · **F2** name a device · **F1** guide for the current tab · **Ctrl+,** settings.

## 3. Scanning

1. Pick or type a **Range**:
   - `192.168.1.0/24` – a whole network (254 addresses).
   - `192.168.1.10-50` or `192.168.1.10-192.168.1.50` – a span.
   - `10.0.0.5` or `nas01.company.local` – one host.
   - Several ranges separated by commas.
2. Pick **Ports**: *No port scan* (fastest) · *Quick ports (16)* · *Common ports (64)* · *All 1–65535* (very slow).
3. Press **SCAN** (F5). Devices appear as they are found. Press **STOP** (Esc) to stop early.

Up to 65,536 addresses per scan. A /24 usually finishes in 5–15 seconds.

**How devices are found:** ICMP ping → TCP connect to a few common ports (finds hosts that block ping) → ARP table for MAC
addresses (same LAN only) → NetBIOS and DNS names → vendor lookup by MAC.

Right-click a device to open its web admin page, Remote Desktop, SSH, its shared folders, scan its ports, ping it, wake it
(Wake-on-LAN), name it, or copy IP / MAC / the whole row.

## 4. Reading the results

| Column | Meaning |
|---|---|
| IP address | **Blue** = seen for the first time (not yet in the Inventory) |
| Name | Your own name (green) · *this computer* · *Default gateway* |
| Host name | DNS or NetBIOS name reported by the device |
| MAC | Only for devices on the same LAN. Devices behind a router have no MAC here |
| Vendor | Looked up from the first 6 hex digits of the MAC. **Random MAC** = phone / laptop using Wi-Fi privacy addresses |
| Device type | Guessed from open ports, vendor and TTL – may be wrong; fix it in the Inventory |
| Open ports | **Orange** = remote administration (RDP, SSH, SMB, VNC…) · **Red** = legacy cleartext (Telnet, FTP…) |
| Latency | Response time |

> 💡 **Red** ports should be closed or replaced by encrypted protocols (Telnet → SSH, FTP → SFTP). **Orange** ports should only
> be reachable from the admin network, never from the Internet.

## 5. Device inventory

The Inventory remembers **every device ever seen** (keyed by MAC; by IP for routed hosts): first seen, last seen, last IP and the
**name, group and note** you give it.

- **Name & note** (F2 or double-click): a friendly name, a group, a note and the **Approved** flag.
- **Status** column: *Online* (in the latest scan) · *Not approved* (unknown device you have not confirmed yet).
- **Export CSV** for Excel.

> 💡 Tip: after the first scan, approve all known devices. From then on every new *Not approved* device deserves a look.

## 6. Tools

- **Ping** – continuous ping with loss and latency statistics; falls back to TCP for hosts that block ping.
- **Port scan** – one host with a custom list: `common`, `quick`, `all` or `22,80,443,8000-8100`. **Read banners** shows service
  versions.
- **Subnet calculator** – `192.168.1.10/24` or `10.0.0.1 255.255.0.0`: network, broadcast, host range, host count.
- **Wake-on-LAN** – power on a PC by MAC. It must be wired and have Wake-on-LAN enabled in BIOS.
- **Network adapters** – IP, mask, gateway and MAC of this computer's adapters.

## 7. History & comparison

Each finished scan is saved (can be turned off in Settings). Select a scan to see **changes since the previous scan of the same
range**:

- **New device** – not present last time.
- **Not seen** – present last time, silent now.
- **IP changed** – same MAC, different IP.
- **Ports changed** – ports opened or closed.

**Open result** brings that scan back to the Scan tab; **HTML report** builds a report including the changes.

## 8. Settings

- **General:** language, text size, tinsoftware app promo, automatic update check, proxy.
- **Scan:** threads (default 64), timeout (default 700 ms), DNS names, NetBIOS names, banners, save history. Weak Wi-Fi: use 32
  threads; VPN / remote branches: raise the timeout to 1500–3000 ms.
- **Scope & audit:** see section 9.

Press **SAVE SETTINGS** to apply. Changing language or text size asks to restart the app.

## 9. Scan scope & audit log

- By default tNetKit **only scans private ranges**: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 169.254.0.0/16,
  127.0.0.0/8.
- To scan public addresses (e.g. your company's static IPs) add them to **Extra allowed public ranges**, or enable **Allow public
  IP addresses** – only with written permission.
- The **audit log** (`audit.log` in the data folder) records time, OS account and range of every scan, port scan, Wake-on-LAN and
  scope change.

## 10. Reports

**Export report** (scan bar) offers:

- **HTML report** – overview (devices, new devices, risky ports), change table and device table. Open in a browser, **Ctrl+P** to
  print or save as PDF.
- **CSV** – opens in Excel.
- **JSON** – for other software.

## 11. Command line

`tNetKit-cli` (Linux: `tnkcli`) runs without a window – for servers and scheduled scans. See
[huong-dan-dong-lenh.md](huong-dan-dong-lenh.md) or the **Command line** button in the Guide window.

## 12. Troubleshooting

- **No devices found:** check the range (**Network adapters** button); an active VPN may route traffic elsewhere; raise the timeout.
- **A device you know is on is missing:** it blocks ping and closes every port (sleeping phone, strict firewall) – on Windows,
  same-LAN devices are still found via ARP. Scan again.
- **No MAC:** the device is behind a router – a network limitation, not a bug.
- **Vendor is "Random MAC":** Wi-Fi privacy address. Name it in the Inventory.
- **Blocked as "public address":** see section 9.

## 13. FAQ

**Does scanning slow the network?** Barely: a few small packets per address. Scanning *All 1–65535* ports on many hosts is best done
after hours.

**Do I need Npcap / WinPcap?** No. tNetKit uses the operating system's built-in networking.

**Where is data stored?** In the data folder (Settings › Scope & audit › Data folder): `settings.json`, `inventory.json`,
`history/`, `audit.log`. Nothing is sent anywhere.

**Wrong device type?** Types are guessed from ports and vendor – set a name and group in the Inventory.
