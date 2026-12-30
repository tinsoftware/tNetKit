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
14. [Monitoring & alerts](#14-monitoring--alerts)
15. [Security check](#15-security-check)
16. [AI assistant, MCP & server](#16-ai-assistant-mcp--server)
17. [Network map](#17-network-map)
18. [This computer](#18-this-computer)
19. [Device logs (syslog / SNMP trap)](#19-device-logs-syslog--snmp-trap)
20. [Endpoints (inventory agent)](#20-endpoints-inventory-agent)
21. [Pro license](#21-pro-license)
22. [Connection quality](#22-connection-quality)
23. [Switches & ports](#23-switches--ports)
24. [IP addresses](#24-ip-addresses)
25. [Wi-Fi](#25-wi-fi)
26. [Labels & handover pack](#26-labels--handover-pack)
27. [Saved Wi-Fi](#27-saved-wi-fi)
28. [Expiry](#28-expiry)
29. [Printers & UPS](#29-printers--ups)
30. [Rogue DHCP & access points](#30-rogue-dhcp--access-points)
31. [Traffic](#31-traffic)
32. [LAN speed test](#32-lan-speed-test)
33. [Device config backup](#33-device-config-backup)
34. [Email domain check](#34-email-domain-check)
35. [Clock skew & NTP](#35-clock-skew--ntp)

## 1. Install & first run

- **Windows 10/11:** unzip and run `tNetKit.exe`. No installer, no admin rights.
- **Linux:** unzip and run `tNetKit`. ICMP ping (latency, TTL) needs unprivileged ping (`net.ipv4.ping_group_range`); otherwise
  tNetKit falls back to TCP probes.
- Windows Defender or your antivirus may ask on the first scan because the app sends many packets – choose **Allow**.

On first run the **Range** box already holds your network (e.g. `192.168.1.0/24`). Press **SCAN**.

## 2. Main window

- **Header** (right): **version button** · Admin rights · Language · Text size · Guide (F1) · About · Settings.
  **Click the tNetKit logo / name** (top left) to open About.
- **Version button** (always there, first on the right): **green** = latest version · **orange** = a new version exists (*Version 0.1.14
  available*), is downloading or is downloaded and waiting for a restart · **red** = your version is **outdated** (a newer one came out
  30+ days ago, or you are 2+ versions behind) · dark = not checked yet. Click: green opens About, orange / red opens the update panel
  (*What's new* + **UPDATE NOW**), dark checks now. In a narrow window it shrinks to an icon + the version number.
- **Scan bar:** **Range**, **Ports**, **SCAN** (press again to stop), **Export report**, **Network adapters** (opens the **This computer** tab, section 18).
- **Tabs:** Scan · Inventory · Network map · Monitoring · Security · This computer · Tools · History · Settings.
- **Status bar:** status text and progress while scanning.

Shortcuts: **F5** scan · **Esc** stop · **Ctrl+F** filter · **F2** name a device · **F1** guide for the current tab · **Ctrl+,** settings.

## 3. Scanning

1. Pick or type a **Range**:
   - `192.168.1.0/24` – a whole network (254 addresses).
   - `192.168.1.10-50` or `192.168.1.10-192.168.1.50` – a span.
   - `10.0.0.5` or `nas01.company.local` – one host.
   - Several ranges separated by commas: `192.168.1.0/24, 192.168.2.0/24` – scanned together in one pass.
   - `@local` – all networks of this computer, following the current network (good for scheduled scans: still correct after a
     Wi-Fi / DHCP change); `@local24` – the /24 network of each adapter.

   **Scanning several networks at once:** the **This computer's networks** button (computer icon, next to the Range box) lists
   the networks of the active adapters: *All networks of this computer* (fills every network, comma-separated) · *Include
   virtual / VPN adapters* · *@local* · each adapter on its own. Virtual / VPN adapters without a gateway (VMware, VirtualBox,
   Hyper-V, Docker, WSL, WireGuard, TAP…) are **not** scanned by default: they are virtual networks inside the computer and
   rarely hold real devices. The **/24** button turns each range into the /24 network containing it (`10.0.19.7` →
   `10.0.19.0/24`); with an empty box it uses the /24 of each adapter. When two or more ranges are scanned the results are
   **grouped by network** (a heading row `10.0.19.0/24 · 12 devices online`) with an extra **Network** column; type a network in
   the filter box to see only that one.

   > 💡 **Terminology:** "class C" comes from classful A / B / C addressing, retired in 1993 (CIDR). The correct term today is a
   > **/24 network** (mask `255.255.255.0`, 254 usable addresses). For networks with a larger mask (e.g. /16 = 65,534 addresses)
   > tNetKit narrows to the /24 around this computer for speed; to scan the whole network type the range, e.g. `10.0.0.0/16`.
2. Pick the **Mode** (see *Device status* below):
   - **Update scan** (default) – keeps known devices in the range (from the Inventory, by last IP). Devices that respond look
     normal; devices that do not respond stay in the table, **greyed out**, with status **Offline** and **Last seen**.
   - **Fresh scan** – clears previous results; the table only holds devices that respond this time (as when scanning an
     unfamiliar network).

   Changing the mode after a scan updates the table at once, no rescan needed. Both modes save history and update the Inventory
   the same way – scan history only records devices that responded.
3. Pick **Ports**: *No port scan* (fastest) · *Quick ports (16)* · *Common ports (64)* · *All 1–65535* (very slow).
4. Press **SCAN** (F5). Devices appear as they are found. Press **STOP** (Esc) to stop early.

Up to 65,536 addresses per scan. A /24 usually finishes in 5–15 seconds.

**Device status** (*Latency* column, count line above the table – e.g. `85 devices online · 46 offline`):

| Status | Meaning |
|---|---|
| **Online** | Responded in this scan (ICMP, TCP or ARP) – Latency shows the response time |
| **Offline** | Already in the Inventory, last IP inside the scanned range, but **did not respond** this time: powered off, unplugged, moved to another network, or a firewall blocks every probe. The row is greyed out with a grey icon; **Last seen** tells when it last responded |
| **Unknown** | The scan is running or was **stopped early** – the address may not have been probed yet, so it is not called Offline |

Offline devices are matched by **MAC** (same LAN) or by IP (behind a router): a device that answered at another IP (new DHCP
lease) is not offline. Addresses that never had a device are not listed. Offline devices still support right-click ›
*Wake-on-LAN*, *Rescan this device*, name & note. To be **alerted** when an important device drops off, use the **Monitor** tab
(section 14) – the results table only shows the state at scan time.

**How devices are found:** ICMP ping → TCP connect to a few common ports (finds hosts that block ping) → ARP table for MAC
addresses (same LAN only) → NetBIOS and DNS names → vendor lookup by MAC.

Right-click a device to open its web admin page, Remote Desktop, SSH, its shared folders, scan its ports, ping it, wake it
(Wake-on-LAN), name it, or copy IP / MAC / the whole row.

**Network summary (after a scan):** when a scan finishes, the **Network summary** pane opens to the right of the table (the
**Network summary** button shows / hides it). It gathers everything tNetKit knows about the current network: subnet and device
count, the adapter in use (speed, duplex, Wi-Fi), router / gateway (model via UPnP, WAN connection, admin ports), DHCP server,
DNS (router, public or internal), NAT (double NAT, carrier-grade NAT), ports opened to the Internet via UPnP, firewall and network
profile, VPN, IPv6 and legacy / risky services on the network. **Findings** are ranked (Risk · Warning · Info); select one to see
how to fix it. **Check Internet** asks for your public IP (api.ipify.org) to detect double NAT / CGNAT – only when you click.
**Copy** to paste it for a colleague or an AI assistant.

## 4. Reading the results

| Column | Meaning |
|---|---|
| IP address | **Blue** = seen for the first time (not yet in the Inventory) |
| Name | Your own name (green) · *this computer* · *Default gateway* |
| Host name | DNS or NetBIOS name reported by the device |
| NetBIOS group | Workgroup or NetBIOS domain of Windows PCs / NAS |
| MAC | Only for devices on the same LAN. Devices behind a router have no MAC here |
| Vendor | Looked up from the first 6 hex digits of the MAC. **Random MAC** = phone / laptop using Wi-Fi privacy addresses |
| Device type | Guessed from open ports, vendor and TTL – may be wrong; fix it in the Inventory |
| Open ports | **Orange** = remote administration (RDP, SSH, SMB, VNC…) · **Red** = legacy cleartext (Telnet, FTP…) |
| User | User name announced over NetBIOS (only older Windows / special setups – usually empty on modern PCs) |
| Note | Your note from the Inventory (green) |
| Latency | Response time · **Offline** / **Unknown** for known devices that did not respond this time (section 3) |
| Network | Only shown when scanning several ranges (section 3) |
| Last seen | Scan time for online devices; date and time of the last response for offline devices |

> 💡 **Red** ports should be closed or replaced by encrypted protocols (Telnet → SSH, FTP → SFTP). **Orange** ports should only
> be reachable from the admin network, never from the Internet.

- **Sort:** click a column header (click again to reverse). With several ranges, sorting happens inside each network group.
- **Expand:** the **Expand all** / **Collapse all** buttons on the bar (Ctrl + + / Ctrl + −), or select a device and press → / ←.
  Each device then lists its **services** on open ports (with the banner when *Read service banners* is on) and its **SMB shared
  folders**. Double-click (or Enter) a child row to open it: web page, Remote Desktop, SSH, FTP, shared folder; right-click a
  shared folder › *Open shared folder in tFolderAudit* to see its size / permissions.
- **SMB shared folders** are only listed (like `net view`) with the signed-in user's rights, when port 445 is open; hidden `$`
  shares are skipped. On / off with *Query NetBIOS names & SMB shared folders* (Settings › Scan). Linux / macOS need `smbclient`.
- **Details:** the **Details** button opens the right pane (it shares the place of the Network summary): status, guessed OS, role
  (gateway, DNS server), NetBIOS, Inventory data (name, group, note, first / last seen), services & shared folders (double-click to
  open). The copy button takes all details.
- **Copy** (right-click): IP · MAC · name · row · **whole table** (paste straight into Excel / Google Sheets).
- **Rescan this device** (right-click): rescans only that address in the background and updates only its row – the current
  results stay.
- **Favorites:** right-click › *Add to Favorites*. The **Favorites** page (next to *Scan results*) lists these devices with their
  state in the latest scan, last IP, group and note; **Re-check** rescans only the Favorite devices. The Favorite mark is stored in
  the Inventory (not a separate list). For alerts when a device goes down, use the **Monitoring** tab (section 14).

## 5. Device inventory

The tab has 5 pages (left column): **Network devices** (everything found by scans – described below) · **Endpoints (agent)** –
inventory of Windows / Linux computers sent by the agent (section 20) · **Switches & ports** (section 23) · **IP addresses** (section 24) · **Config backup** (section 33).

The Inventory remembers **every device ever seen** (keyed by MAC; by IP for routed hosts): first seen, last seen, last IP and the
**name, group and note** you give it.

- **Name & note** (F2 or double-click): a friendly name, a group, a note and the **Approved** flag.
- **Status** column: *Online* (in the latest scan) · *Not approved* (unknown device you have not confirmed yet).
- **Export CSV** for Excel; **Import CSV** loads prepared names / groups / notes (same columns as the export – only changed
  rows are updated, unknown devices are added).

> 💡 Tip: after the first scan, approve all known devices. From then on every new *Not approved* device deserves a look.

## 6. Tools

The left column has 3 groups: **Diagnostics** (Ping · Traceroute / MTR · DNS lookup · Email domain · Website check (HTTP) · SSL/TLS · WHOIS) ·
**Local network** (Port scan · Device discovery · Wake-on-LAN · LAN speed test · Clock skew & NTP) · **Calculators & lookup** (Subnet calculator · MAC lookup · Reference).

- **Ping** – continuous ping with loss and latency statistics; falls back to TCP for hosts that block ping.
- **Port scan** – one host with a custom list: `common`, `quick`, `all` or `22,80,443,8000-8100`. **Read banners** shows service
  versions.
- **Subnet calculator** – `192.168.1.10/24` or `10.0.0.1 255.255.0.0`: network, broadcast, host range, host count.
- **Wake-on-LAN** – power on a PC by MAC. It must be wired and have Wake-on-LAN enabled in BIOS.
- **MAC lookup** – vendor from the IEEE OUI table built into the app (no Internet, nothing is sent). Accepts any format
  (`AA:BB:CC:DD:EE:FF`, `aa-bb-…`, `aabb.ccdd.eeff`, prefix `AA:BB:CC`); **Paste & look up** takes a whole `arp -a`, `ip neigh` or
  switch MAC table. Flags random MACs (phones / laptops with a *private Wi-Fi address*), virtual machines (VMware, Hyper-V,
  VirtualBox, KVM, Docker), VRRP / HSRP virtual MACs, multicast / broadcast, and whether the MAC is **online** in the last scan or
  **in the device inventory**. Type a vendor name (e.g. `hikvision`) to list all its devices. From the Scan tab: right-click ›
  **MAC & vendor lookup**.
- **Network adapters** – moved to the **This computer** tab (section 18), together with diagnosis, IP / DNS settings and drivers.
- **Traceroute / MTR** – the path to a host router by router (hops); MTR measures loss and latency per hop over several rounds.
- **DNS lookup** – A, AAAA, MX, TXT, NS, CNAME, SOA, SRV, CAA records (enter an IP for a reverse lookup); optional custom DNS server.
- **Email domain** – MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI per the RFCs, with a score and suggested records (section 34).
- **Clock skew & NTP** – how far this computer and your devices are off (NTP), alerts above a threshold (section 35).
- **SSL/TLS** – certificate (issuer, expiry, name match) and TLS version. From the Scan tab: right-click › Check SSL/TLS.
- **Website check (HTTP)** – status code, redirect chain, missing security headers (HSTS, CSP, X-Frame-Options…).
- **WHOIS · Public IP** – owner of an IP / domain / AS number (RDAP) and your network's public IP. Needs Internet.
- **Device identification** – listens to mDNS & SSDP/UPnP for names, makes and models (TVs, printers, NAS…); reads SNMP v2c
  (name, description, uptime) when you enter the community of a device you manage.
- **Reference** – a field handbook that works offline: **copper cabling** (Cat5e–Cat8, T568A / T568B, installation, wiremap
  testing), **fibre** (OM1–OM5 / OS2, LC / SC / MPO, UPC / APC, loss budget), **special IP ranges** (RFC 1918, CGNAT, APIPA,
  subnet table, IPv6), **service ports**. Every topic has the same outline: pocket card → terms → specs → installation → testing →
  common faults → related in tNetKit → standards. Search ignores diacritics; links open the related tool / tab directly (e.g.
  Subnet calculator, This computer › Adapters); **Open in browser (print)** to take a printout on site; switch the content
  language Tiếng Việt / English at the bottom.

## 7. History & comparison

Each finished scan is saved (can be turned off in Settings). Select a scan to see **changes since the previous scan of the same
range**:

- **New device** – not present last time.
- **Not seen** – present last time, silent now.
- **IP changed** – same MAC, different IP.
- **Ports changed** – ports opened or closed.

**Open result** brings that scan back to the Scan tab; **HTML report** builds a report including the changes.

## 8. Settings

- **General:** language, text size, tinsoftware app promo.
- **Scan:** threads (default 64), timeout (default 700 ms), DNS names, NetBIOS names, banners, trace routes
  (traceroute – draws the right edge router / VPN gateway / subnets on the map, section 17), save history; **Device discovery**:
  mDNS (.local) names while scanning, SNMP community (used by Switches & ports, Printers & UPS, Discovery – tNetKit never guesses a community). Weak Wi-Fi: use 32
  threads; VPN / remote branches: raise the timeout to 1500–3000 ms.
- **Scope & audit:** see section 9.
- **Alerts & scheduled scans:** see section 14.
- **AI assistant (MCP):** MCP, add to the AI assistants on this computer, web dashboard port, access token – see section 16.
- **Linked apps** (tKit Link): other tinsoftware apps on this computer (tFolderAudit, tVideoAuto, tCleanKit) – status (version, where it
  was found), **Open**, **Install / reinstall…** (Windows / macOS: downloads the latest version from the official release page,
  verifies SHA-256 and installs it **straight into the folder you choose** – suggested next to tinsoftware apps you already have, e.g.
  `E:\SOFTWARE\tNetKit` → `E:\SOFTWARE\tFolderAudit`, otherwise `%LOCALAPPDATA%\tinsoftware\<app>`; a folder holding other files asks
  to use a subfolder – no admin rights; Linux: opens the download page), **Choose path…** (for unusual install locations), **Move…**
  (when the app is installed: moves its whole install folder, keeping settings, and fixes shortcuts; that app fixes its own parts the
  first time it runs from the new place), **About**. tNetKit looks in this order: the path you chose → apps that have run before (each tinsoftware
  app records its own location when it runs) → sibling folder → usual install locations. Apps call each other only with
  command-line arguments, never read each other's data, and send nothing out.
  Other apps open tNetKit with `tNetKit --page <page>` – e.g. tFolderAudit uses `--page shares --for tfa` (Network scan tab, latest
  results, shared folders expanded → right-click › Open in tFolderAudit).
- **Browser – tKit tinsoftware extension** (bottom of the Linked apps page): **CONNECT BROWSERS** registers tNetKit with Chrome, Edge,
  Chromium, Brave, Cốc Cốc and Firefox found on this computer (current account only, no admin rights) so the **tKit tinsoftware** extension can
  use tNetKit: right-click an IP / MAC / domain on a web page › **Ping · Port scan · MAC lookup · WHOIS · DNS lookup · Email domain check · Look up in inventory** (email: the part after `@`);
  results show in a small extension window with **Open in tNetKit**. The extension talks to tNetKit through the browser's Native Messaging –
  **no network port is opened** and your browsing history is not read; port scans still follow the **authorised scan scope** and are written to
  `audit.log`. **Disconnect** removes the registration.
  In the extension popup, the tNetKit panel has **This computer's network** (local ranges, IP, gateway, adapters) and **Scan this computer's
  network** (table of IP · name · MAC · vendor · type · open ports). The **web app** tnetkit.tinsoftware.net (tool *Local network (via app)*)
  can also ask tNetKit on this computer to show the network, scan the LAN and ping – the first time the extension asks **ALLOW / DENY**
  (revoke in the extension Options). Scans from the browser cover **private ranges only** (even if Settings allow public addresses), at most /22
  (1024 addresses), and are written to `audit.log`; they are **not** saved to History, the inventory or alerts; results stay in the browser.
- **License & updates** (last page, same as tFolderAudit): Pro status, **Activate Pro…**, **Buy a license** (see section 21);
  auto-update, **Check for updates**, **Clean up old versions**, proxy, current version.

Press **SAVE SETTINGS** to apply. Changing language or text size (here or with the Language · Text size buttons in the header) applies **immediately**, no restart: the tab you are on, scan results and the open map stay; a running scan, the device log receiver, the inventory / flow / config receivers, monitoring and scheduled scans keep running. Only when a dialog is open (e.g. log receiver settings) does the app ask to restart as before.

**Automatic updates** (Settings › License & updates › Updates):

- **Check for updates at startup** – at most once every 6 hours.
- **Auto-update: download new versions and restart** (Windows / macOS): a new version is downloaded in the background and verified
  with SHA-256; when no scan is running, tNetKit counts down 10 seconds and restarts on the new version. **Later** installs it
  when you quit. With this option off, only the orange version button appears in the header – click it to read
  *What's new* and choose **UPDATE NOW** · **Later** · **Skip this version**.
- **Check for updates** checks now; **Clean up old versions** removes old versions / temporary files from previous updates (also
  done automatically on start).
- Linux or a read-only app folder: tNetKit only tells you about the new version and opens the download page.
- tNetKit's **Install folder** + **Open folder** · **Move…**: copies the whole install folder (settings, portable data) to a new place,
  restarts the app there and deletes the old one; fixes Desktop / Start menu shortcuts, sleep / wake schedules (Task Scheduler), AI
  assistants (MCP) and start with the computer. Installs that keep data in `%APPDATA%` (read-only app folder) do not move the data. The
  inventory agent (service) is installed separately and is not affected.

## 9. Scan scope & audit log

- By default tNetKit **only scans private ranges**: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 169.254.0.0/16,
  127.0.0.0/8.
- To scan public addresses (e.g. your company's static IPs) add them to **Extra allowed public ranges**, or enable **Allow public
  IP addresses** – only with written permission.
- The **audit log** (`audit.log` in the data folder) records time, OS account and range of every scan, port scan, Wake-on-LAN and
  scope change.

## 10. Reports

**Export report** (scan bar) opens a dialog with a **preview**: pick the format and contents on the left, see each A4 page on
the right exactly as it prints (the preview updates as you change options; **Fit to window / 50–150%** to zoom).

- **HTML report (print / save PDF)** – a header band (title, **Organization**, **Prepared by**, range, time) and the sections you
  pick: **Overview** (devices, changes, devices with legacy protocols, high findings), **Changes since previous scan**,
  **Device list** (with or without **MAC & vendor columns**), **Security check** (score, grade, findings – run it on the
  Security tab first), **Network map** (your map from section 17, or an automatic one). Open in a browser, **Ctrl+P** to print
  or save as PDF.
  **Unbranded report · PRO**: drops the tNetKit name, logo and the *Generated by tNetKit* footer – the header shows only your
  **Organization**, the footer the time and author (for reports sent to clients / management under your own name). Also applies
  to *Network map (HTML)* and the **HTML report** on the History tab; command line `--html … --clean`.
- **CSV table (Excel)** – opens in Excel.
- **JSON** – full data for other software.
- **Network map (HTML)** – the map only, opens in a browser.
- **Summary for AI assistants (copy)** – no file; copied to the clipboard (section 16).
- **Network handover pack (HTML) · PRO** – a document for whoever takes over the network, no passwords (section 26).

Organization, author and the chosen sections are remembered. Reports from the command line (`--html`) and the History tab use
the same layout.

## 11. Command line

`tNetKit-cli` (Linux: `tnkcli`) runs without a window – for servers and scheduled scans. See
[huong-dan-dong-lenh.md](huong-dan-dong-lenh.md) or the **Command line** button in the Guide window.

## 12. Troubleshooting

- **No devices found:** check the range (**Network adapters** button, or **This computer › Overview & diagnosis**); an active VPN may route traffic elsewhere; raise the timeout.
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
Scan history is kept for **365 days** on a new install (upgrading from an older version: kept forever as before) – change it in Settings › Scan › *Keep scan history (days)*, 0 = keep forever; older scans are
deleted when a new one is saved, and the 20 most recent are always kept – frequent scheduled scans do not fill the disk or slow the app.

**Wrong device type?** Types are guessed from ports and vendor – set a name and group in the Inventory.

## 14. Monitoring & alerts

The **Monitoring** tab has 6 pages: **Uptime** (below) · **Device logs** – syslog / SNMP trap receiver (section 19) · **Connection quality**
(section 22) · **Expiry** (section 28) · **Traffic** (section 31) · **Printers & UPS** (section 29).

**Uptime** keeps watching important hosts (router, servers, cameras, intranet sites):

- Enter a **target**: `192.168.1.1` (ping) · `192.168.1.10:3389` (TCP port) · `https://intranet.example.local` (web page), a
  name and a check interval (seconds), then **Add**. From the Scan tab: right-click a device › **Add to monitoring**.
- The list shows *Up* / *Down*, recent latency and uptime. **Check now**, **Pause / resume**, **Delete**.
- A target is only reported down after **several failures in a row** (fewer false alarms) and is up again on the first reply.
- Up to 8 targets are checked **at the same time** – one slow web page does not delay the others. The summary line above the table
  shows *monitoring is running · last check* (time), *off* or *not responding* (restart the app).

**Alerts** (Settings › Alerts & scheduled scans) are sent by **Telegram** (bot token + chat id), **email** (SMTP server) or **webhook**
(JSON POST to your own system – Slack, Teams, n8n…). Every channel has a **Send test** button. Choose what to alert on:

- **Unknown device** – a device not in the Inventory appears.
- **Router MAC changed** – the default gateway changed MAC, or one MAC holds several IPs: replaced hardware or **ARP spoofing**.
- **Open ports changed** · **Approved device no longer seen** · a monitor going **down** / back up.

**Schedule:** enable *Scan periodically while the app is open*, pick a range (type `@local` to always scan the computer's current network) and an interval (minutes) – the app scans while open and sends alerts.
Enable **Closing the window minimises to the tray** so scheduled scans and monitors keep running after closing the window (to quit: right-click the tray
icon › Quit). To run even when nobody is signed in, use the command-line `--agent` (section 16).

Email passwords and Telegram bot tokens are encrypted in `settings.json` (Windows: DPAPI, per OS account).

## 15. Security check

The **Security** tab reviews the latest scan for risky configurations – **read-only**: no logins, no password attempts, no
exploits, nothing is changed on any device.

- Press **SECURITY CHECK**. Each finding has a severity (*High / Medium / Low / Info*), an explanation and **how to fix**;
  each address gets a 0–100 score and an A–F grade.
- What is checked: legacy unencrypted protocols (Telnet, FTP…), exposed remote-admin ports (RDP, SMB, VNC…), databases listening
  on the network, expired / self-signed SSL/TLS certificates and old TLS versions, possibly outdated software from banners
  (*suspected – check patches*).
- **Confirmation probes** (optional): sends a few harmless extra packets to confirm – SMB1, VNC without password, Redis / Docker /
  Elasticsearch / Memcached open without authentication, UPnP. Confirmed findings say *Confirmed*, the rest *Suspected*.
- **HTML report** exports the findings for your IT team. The scan report (section 10) includes the security check too.

High findings are sent as alerts (when a channel is enabled).

## 16. AI assistant, MCP & server

- **Summary for AI assistants** (Export report › format *Summary for AI assistants*): copies a plain-text network summary (devices, risky ports, changes,
  findings) to paste into ChatGPT, Claude, Gemini… and keep asking. Review it first if it contains internal host names.
- **MCP** (Settings › AI assistant (MCP)): tNetKit is an **MCP** (Model Context Protocol) server so an AI assistant on your
  computer (Claude Desktop, Cursor, VS Code…) can ask tNetKit: inventory, latest scan, diff, DNS lookup, TLS check, security
  check… Scan tools are only enabled with **Allow the AI assistant to scan**, still within the allowed scope (section 9) and
  logged. tNetKit never sends data to any AI service itself.
- **Add to every AI assistant on this computer** (main button, same page): tNetKit writes the `tnetkit` server into the right
  config file of every AI assistant it finds – Claude Desktop (including the Microsoft Store version), Claude Code, Cursor,
  Windsurf, Antigravity, Gemini CLI, VS Code (Copilot), Cline, Codex, LM Studio. The old file is **backed up** first
  (`<file>.bak-tnk-<time>`); other entries are kept. Files broken by a second pasted `{ }` block (Claude reports *Unexpected
  non-whitespace character after JSON*) or by `mcpServers` pasted inside `preferences` are repaired; other errors are left
  untouched and the file is named. Each assistant has a status line (*not found on this computer* · *found, not added* ·
  **added** · *config broken*) with **Add / fix** · **Remove**. Then **quit** the AI assistant completely (Claude Desktop:
  right-click the tray icon › Quit), reopen it and try: *"Are there unknown devices on my network?"*. To do it by hand,
  *Or edit it yourself* has the sample config (**Copy config**) and the Claude Code command. Command line: `--mcp-clients`,
  `--mcp-install <name|all>`, `--mcp-uninstall <name|all>`.
- **Web dashboard** (read-only): `tNetKit-cli --serve` serves `http://127.0.0.1:8765` – monitors, recent alerts, latest scan,
  network map. Exposing it to other hosts (`--bind 0.0.0.0`) requires an **access token** (Settings › AI assistant (MCP) ›
  New token; open `…/?token=<token>` once).
- **Background on a server:** `tNetKit-cli --agent --target 192.168.1.0/24 --every 60` = scheduled scans + monitors + alerts,
  run as a service (Task Scheduler / systemd). Add `--serve` for the dashboard. See [huong-dan-dong-lenh.md](huong-dan-dong-lenh.md).

## 17. Network map

The **Network map** tab draws your network as connected devices – **built automatically from a scan**, then **edited by hand**
to match reality (switches, Wi-Fi, branches, virtual machines…).

- **Drawn by network structure (layer 3 – L3):** during a scan tNetKit **traces routes** (traceroute, no admin rights) to the
  Internet and to one host in each remote network of the scan range, then draws them in order:
  **Internet → edge router → routers / VPN gateways on the path → subnet → devices.**
  - The **edge router** (note *Internet egress (NAT)*) is the last internal router before a public address – not necessarily
    your computer's gateway. E.g. a branch PC whose gateway is a VPN router (DrayTek…) with Internet going through head office
    is drawn *gateway → (VPN) → head-office router → Internet*, not gateway straight to the Internet.
  - The **main router of a network** is the router the Internet path really goes through (the last hop still inside that
    network), not the gateway written on a network adapter. If the computer also has a VPN adapter with an address in the
    same range (its gateway being a VPN gateway, e.g. DrayTek), that VPN gateway is drawn as a **device inside the subnet**
    with the note *Gateway of another network adapter (VPN / secondary network)* and does not replace the main router.
  - **Subnet:** each network in the scan range becomes a node labelled with its CIDR (*Internal network* · *Remote network* ·
    *Network over VPN*), connected to that network's router; devices connect to their subnet node.
  - **VPN links (dotted, green):** this computer's VPN adapter (PPP, L2TP, SSTP, OpenVPN, WireGuard, FortiClient, DrayTek Smart
    VPN…) → Internet *VPN (this computer)* → VPN gateway; between two consecutive internal routers whose latency jumps by 8 ms
    or more the link is marked *VPN / WAN · +n ms* (an estimate – routers in the same building differ by under 1–2 ms).
    Right-click a link to change its kind if it is wrong.
  - Turn off in **Settings › Scan › Trace routes (traceroute)…** (command line: `--no-trace`). Older scans without traced
    routes are drawn as before: Internet → gateway → devices. Linux needs unprivileged ICMP (`net.ipv4.ping_group_range`),
    otherwise this step is skipped.
- **Redraw by network structure** (route icon next to *Update from last scan*): removes the links between scanned devices,
  then reconnects and re-lays out the map from the traced routes – use it when an older map is wrong (e.g. a VPN gateway
  connected straight to the Internet). Names, notes and nodes / links you added are kept; **Ctrl+Z** undoes it.
- **Network structure** (network icon in the toolbar): tNetKit **recognises the situation** by a common standard from the evidence
  collected while scanning (adapter routing table, path to the Internet, path to each network, VPN / second adapters) – each
  situation comes with its **evidence** and **how to configure it**:

  | Situation | Detected when |
  |---|---|
  | Single router | only 1 internal router on the path to the Internet (gateway = edge router) |
  | Several router tiers (double NAT / core router / L3 switch) | 2 or more RFC 1918 routers in different networks before a public IP |
  | ISP CGNAT | a 100.64.0.0/10 hop on the path to the Internet |
  | Full-tunnel / split-tunnel VPN | the first Internet hop is the VPN adapter's gateway / only some networks go through the VPN adapter |
  | VPN gateway / secondary router in the LAN | the path to another network goes through a LAN device that is not the main router (e.g. a DrayTek site-to-site VPN) |
  | Adapter gateway is not the main router | the adapter's gateway differs from the last hop inside the network on the Internet path |
  | Several adapters with a gateway | LAN + Wi-Fi, two Internet links (Windows picks by metric) |
  | Several subnets / VLANs · Remote network over VPN / WAN | scanned networks reached through a router · latency jump ≥ 8 ms between 2 routers |
  | Hidden hops · Path not traced | routers that do not answer traceroute · no trace results |

  **Settings** (take priority over detection, saved in `networks.json` in the data folder):
  - **Per network** (CIDR): *Name* (e.g. Head office), *Type* – LAN · VLAN / subnet at the same site · Remote network · Guest network ·
    DMZ · Server network · Management network · Branch over site-to-site VPN · Network via this computer's VPN · Ignore (not drawn);
    *Router* (the network's L3 gateway – the subnet node links to it); *Via* (the intermediate device to reach a remote network,
    e.g. a VPN router in the LAN). Networks that cannot be traced (traceroute blocked) can be declared too – the map is still right.
  - **Device roles** (by IP – set here or when editing a device on the map, *Role* field): Edge router · ISP modem / router (double
    NAT) · Internal router · Layer 3 switch · Firewall · VPN gateway · Not a router.
  - Example: a branch with main router 192.168.1.1 and a DrayTek router 192.168.1.254 with a VPN to the head office 10.20.0.0/24: give
    192.168.1.254 the role *VPN gateway*, declare 10.20.0.0/24 as *Branch over site-to-site VPN* with *Via* = 192.168.1.254 → the map:
    Internet → 192.168.1.1 → local network → 192.168.1.254 ⇢ (VPN) → head-office router → 10.20.0.0/24.
  - **SAVE & REDRAW** saves the settings and redraws the map (Ctrl+Z to undo). Command line: `--net-structure [--json]`; AI
    assistant: MCP tool `net_structure`.
- **Update from last scan:** adds the devices of the latest scan. New devices are connected to their subnet (or to the router
  when there are no traced routes; phones over Wi-Fi) and placed automatically; existing devices keep their position and your connections. Tick **Auto-update on scan** to update
  the map after every scan (scheduled scans too). Devices not seen in the latest scan have a pink background and a grey dot.
  The **DNS servers** this computer uses are drawn too: when found by the scan they get the note *DNS server in use* (router,
  Pi-hole, domain controller…; an unknown device becomes a *Server*); public DNS (8.8.8.8, 1.1.1.1…) becomes a **DNS · provider**
  node connected to the Internet; an internal DNS on another network becomes a **DNS** node connected to the router.
- **Add device:** pick a type (router, switch, Wi-Fi, firewall, server, PC, printer, camera, NAS, phone, IoT, VM,
  cloud / branch, subnet, Internet…). Double-clicking an empty area also adds a device there.
- **Connect:** press **Connect** (or **Ctrl+L**), click the first device then the second; **Esc** to stop. Right-click a
  connection to change it to **Cable (LAN)** · **Wi-Fi** (dashed) · **Internet (WAN)** · **VPN**, or **Delete connection**.
- **Edit a device:** double-click (or right-click › Edit…) to set name, type, IP address, note. Names you set in the inventory
  are shown in green.
- **Move & view:** drag devices (snaps to a 10 px grid, hold **Shift** to place freely); drag the background to pan; scroll to
  zoom; **Fit to window** shows everything; **Auto layout** rearranges as a tree. **Delete** removes the selection, **Ctrl+Z** undoes
  (50 steps).
- **Export:** **PNG** image (2×), **SVG**, **HTML** page (print / save as PDF), **JSON** file (open and keep editing in the
  tNetKit web version), or **Copy JSON**. **Import JSON** reopens a saved map or one drawn in the web version.
- **Map list** (left column): every map you are drawing or have saved, most recently edited first, with device count and time.
  Click a map to open it (the open map is saved first). Right-click: **Rename…**, **Duplicate**, **Open diagrams folder**,
  **Delete diagram**. **Import JSON** opens the file as a new map in the list.
- **New map** (the **New** button above the list): enter a name, then choose how to start – **Blank diagram**, **From the latest scan**,
  or one of **10 common templates** ordered by complexity:
  - *Simple:* Home / small room · Small office with a switch.
  - *Medium:* Office + security cameras · Café / hotel – separate guest Wi-Fi · Multi-floor company / departments · Dual Internet links (failover).
  - *Complex:* Virtualised server room + cloud · Public servers (DMZ) · Head office + branch over VPN · Three-tier enterprise
    network (core – distribution – access).

  Templates contain only devices, links and role notes, **no IP addresses** – rename devices and set IPs for your network, or
  press **Update from last scan** to merge your real devices in.

Each map is a JSON file in the `maps` folder of the app data folder (an older `netmap.json` moves to `maps/main.json`
automatically) – it is never sent anywhere. The tNetKit web version has the same map list and templates.

## 18. This computer

The **This computer** tab gathers tasks on the PC running tNetKit, in 5 pages (left column): **Overview & diagnosis** ·
**Adapters** (top bar: *Details* · *IP configuration* · *Driver*) · **Wi-Fi** (*Nearby* · *Saved*) · **Network activity**
(*Apps* · *Connections* · *Listening ports* · *Data usage*) · **Sharing** · **Power & wake**
(*Schedules* · *Checks & Wake-on-LAN* · *What wakes the computer?*).
The **Network adapters** button on the scan bar opens the Adapters page. Every **read** needs no admin rights; every **change** asks
first, shows the exact command, then requests elevation (Windows: UAC; Linux: pkexec) – per action. Each action is written to
`audit.log`.

**Administrator (header button, as in tFolderAudit):** tNetKit **never** elevates by itself. The yellow **Run as administrator**
button restarts the app through UAC – *only when you click it*. While elevated the button turns green (**Administrator**): showing
Wi-Fi passwords, setting IP / DNS, opening firewall ports… run directly without a UAC prompt each time (still confirmed, still
auto-reverted, still written to `audit.log`). Without it nothing changes (elevation per action). Linux / macOS: the button only
shows when the app runs as root.

- **Overview & diagnosis** – layer-by-layer troubleshooting like a technician: adapter (physical / link) → IP & DHCP → gateway →
  DNS → Internet → captive portal → public IP. A path diagram *this computer → adapter → router → Internet → services* is colored
  by result with latency. Select a step to see details and **how to fix it**; steps with a safe fix show a button (e.g. *Use DNS
  1.1.1.1*, *Renew IP*). Untick **Also check the Internet** to test the local network only. **Report** saves an HTML page.
- **Adapters › Details** – every adapter: status, speed, duplex, IP / gateway / DNS, MAC, Wi-Fi (SSID, band, channel, signal, security),
  driver; the adapter reaching the Internet is marked ★. A 90-second throughput graph. Buttons **Set IP / DNS…**, **Disable /
  Enable adapter**, **More actions** (restart adapter, renew IP, flush DNS cache, switch Public / Private profile, advanced
  properties, reset TCP/IP).
- **Set IP / DNS** – *Automatic (DHCP)* or *Static IP* (IP, prefix length, gateway); **Check for IP conflict** pings / ARPs before
  applying. Automatic or preset DNS (Cloudflare, Google, Quad9, AdGuard…). **Auto-revert after 60 seconds** (recommended): after
  applying, test the network and click **KEEP CHANGES**; if the network drops or you do not click, the old settings come back (like
  *commit confirmed* on network gear).
- **Network activity › Apps** – which apps are using the network, in real time (like the *Network* column in Task Manager /
  *Processes with Network Activity* in Resource Monitor): **Send / Receive** per second (Kbps / Mbps), a **60 seconds** chart,
  **Sent / Received** since measuring started, connections, top destination. Select an app for details, its connections and
  **tips to reduce** usage for typical bandwidth hogs (OneDrive / Google Drive / Dropbox syncing, Windows Update / Delivery
  Optimization, Steam, torrents, video calls…). Right-click: *Open file location* · *Block network access (firewall)…* / *Unblock*
  (Windows – rule "tNetKit - block …", confirmed and shown like every change) · *End process…*.
  How it measures – **no packet capture, no driver**: Windows uses ETW (the Microsoft-Windows-Kernel-Network event provider, the
  same source as Resource Monitor), so it **needs administrator rights** – otherwise the page shows a **Run as administrator**
  button; Linux uses `ss -tinp` (byte counters per TCP connection – run as root to see every process; UDP is not measured);
  macOS uses `nettop`. Overview & diagnosis shows *Using the network: …* (top 3 apps) – click it to open this page.
- **Network activity › Connections** – which program connects where (TCP / UDP, IPv4 and IPv6): a band diagram (top 7 programs →
  top 7 destinations, the rest grouped as *Other*) and the connection table (protocol, addresses, state, process, **sent /
  received** while the Apps page is measuring). Band width = **number of connections**; bandwidth per app is on the Apps page.
- **Network activity › Listening ports** – programs waiting for other computers to connect (like *Listening Ports* in Resource
  Monitor): listen address & **scope** (*All network adapters* 0.0.0.0 / :: · *This computer only* 127.0.0.1 · one adapter), process,
  well-known service, **firewall** (Windows – estimated from enabled Inbound rules: *Allowed* · *Blocked (rule)* · *Blocked
  (default)* · *Firewall off*) and a **verdict** (remote administration such as RDP / VNC / SSH should be open only on the LAN /
  VPN; legacy unencrypted protocols such as Telnet / FTP should be turned off). *Hide ephemeral UDP ports* drops the high ports
  browsers open for replies. Unlike the **Security** tab (checks other computers over the network), this looks from inside this computer.
- **Network activity › Data usage** (PRO) – how much data each app used: *Today* · *7 days* · *30 days* · *This month* ·
  *Last month*, filter by network (adapter), daily chart, per-app table, **Export CSV**. tNetKit records while the app (or tray
  icon) is running – `netusage/YYYY-MM.tsv` (day · app · network · bytes sent · bytes received; names and byte counts only, kept 13
  months). Turn it on / off and set **alerts** (an app above *N* Mbps for *M* minutes · an app on the network for the first time –
  the first run only learns, without alerting) in **Settings › Alerts & schedule › Network activity on this computer**. The
  workstation agent (section 20) also reports the top 10 network apps since its previous report (names + byte counts only, no
  destinations; `TNK_NO_NETAPPS=1` turns it off).
- **Sharing** – this computer's shared folders and permissions (warns on *Everyone – Full*), mapped drives, SMBv1 / SMB signing /
  encryption, network discovery per profile. Buttons to turn on discovery & sharing; **Who has shared files open?** opens tFolderAudit › Drives & shares
  (sessions and open files – folder management is tFolderAudit's job).
  **Open in tFolderAudit** (button or right-click): scans the selected share on the Permissions / Largest files tab (section 20).
- **Power & wake › Schedules** – **hibernate** the computer (session saved to disk, survives a power cut) or put it to **sleep**, then
  **wake it automatically on time** (*wake timer*). **Add schedule…**: wake time, optional sleep time, once or recurring (daily ·
  Monday – Friday · weekend – recurring is PRO), open tNetKit after waking. **Sleep now, wake at…** sleeps after a 15-second countdown
  (*Enable / disable* cancels it). Windows: tNetKit creates a Task Scheduler task `\tinsoftware\tNetKit-wake-<id>` with *Wake the computer
  to run this task* (+ `tNetKit-sleep-<id>` at sleep time) – **no administrator rights needed, works with tNetKit closed**. Linux / macOS:
  *Sleep now, wake at…* only (`rtcwake` / `pmset`, administrator rights needed). A computer that is **shut down** cannot wake itself – use
  Wake-on-LAN from another computer (Tools › Wake-on-LAN, with a schedule) or *Power On By RTC* in the BIOS.
- **Power & wake › Checks & Wake-on-LAN** – readiness: hibernate on, *Allow wake timers* plugged in / on battery (many laptops turn it off on
  battery), how deep the system clock (RTC) can wake from, Modern Standby, on battery now, BitLocker pre-boot PIN (waking from hibernate
  stops at the PIN prompt). Wake-on-LAN for **this computer**: wired adapter, *Wake on Magic Packet*, *Wake on pattern match* (turn it off –
  it causes random wakes), adapter allowed to wake the computer, *Fast Startup* (turn it off to receive WoL after shutdown), BIOS reminder.
  *Fixable* rows have a **Fix** button (shows the exact command, then asks for administrator rights).
- **Power & wake › What wakes the computer?** – recent wakes and their **wake source** (Power-Troubleshooter log), devices allowed to wake
  the computer (mouse, keyboard, network adapter – **Stop this device waking…**), active wake timers (`powercfg /waketimers`, administrator
  rights needed – often Windows Update *UpdateOrchestrator*).
- **Adapters › IP configuration** – IP profiles: save several IP configurations (office, home, a device needing a static IP) and apply them quickly, also
  with auto-revert.
- **Adapters › Driver** – adapter driver version, device errors, vendor page link; **Search Windows Update**, **Install selected**, **Rescan
  hardware**. Recommended order: Windows Update → PC maker's page → chip maker's page; never download drivers from unknown sites.

> Change actions run through PowerShell on Windows 10+; on Linux `nmcli` / `ip` are used when present. The demo mode
> (`TNK_DEMO=1`) only shows, it runs no command.

## 19. Device logs (syslog / SNMP trap)

**Monitoring › Device logs** turns this computer into a **central log receiver**: routers, switches, firewalls, NAS, UPS, printers,
Wi-Fi access points… send **syslog** (RFC 5424 / RFC 3164, UDP or TCP) and **SNMP traps** (v1, v2c, v3, including *informs*) to this
computer's IP. tNetKit classifies each event, suggests **what to do** and sends alerts through the channels set up in section 14.

**Getting started**

1. Click **Settings…** – choose the listening ports. Standard ports: syslog **514**, SNMP trap **162** (Windows default). On Linux /
   macOS ports below 1024 need root, so the default is **1514 / 1162** – use these ports when configuring devices.
2. **Allowed sources:** empty = all private IPs; or list ranges / IPs (`192.168.1.0/24, 10.0.0.1-10.0.0.50`). Packets from other
   addresses are dropped, not stored. Each source is limited to 300 packets / second (flood protection).
3. **SNMP:** enter the accepted v1 / v2c **communities** (use your own string, not `public`) and/or **SNMPv3 users** (recommended),
   one per line `name;SHA|SHA-256;auth password;AES|none;privacy password` – passwords of at least 8 characters. HMAC-SHA-96,
   HMAC-SHA-256 and AES-128 are supported; MD5 / DES are **not** (obsolete). Packets with a wrong community, wrong password or
   replayed are rejected and logged as *Rejected* so you know.
4. Click **START RECEIVING**. On Windows click **Open firewall ports** (asks for admin rights once, opens for Domain / Private
   networks and for the tNetKit program only).
5. On each device set the syslog server / trap receiver to **this computer's IP** and the port from step 1 (e.g. Cisco:
   `logging host 192.168.1.50 transport udp port 514`, `snmp-server host 192.168.1.50 version 2c <community>`).
6. Click **Send test** to send one syslog message and one trap to this computer – the line *Tin thử từ tNetKit* means the receiver works.

**Event list:** time, device (its Inventory name if set), type, severity (syslog 0–7), rule, message. Filter by text / IP, level
and type. Select a row for details and **What to do**. The ☰ button: open the log folder, export the filtered view as CSV, copy,
reload 7 days.

**Built-in rules** (standard trap OIDs and common vendor keywords): critical errors, *link down* / *link up*, device restart,
failed login, wrong SNMP community / authentication, hardware (power supply, fan, temperature), loop / broadcast storm / MAC
flapping, Spanning Tree change, IP conflict, DHCP pool exhausted, configuration change, VPN down, BGP / OSPF neighbor lost, UPS on
battery, disk / RAID failure. In **Settings…** add your own **alert keywords** (one per line, `/expression/` = regex) or a **mute**
list (still stored, no alert).

**Alerts:** enable *Send alerts via configured channels*, pick the level (*Warning and above* or *Critical only*) and the **dedup**
time (same device, rule and message alert once per N minutes). Events close together are grouped into one message.

**Storage:** one file per day `logs/devlog-YYYY-MM-DD.jsonl` in the data folder, kept N days and up to M MB (Settings…).
Logs **stay on this computer**, nothing is sent anywhere except the alerts you set up. Starting / stopping the receiver and changing
its settings are written to `audit.log`. The receiver runs while the app is open (also minimised to the tray); to run it all the
time use `--agent` or `--logserver` (command line).

> Not supported yet: syslog over TLS (port 6514), SNMPv3 MD5 / DES, acknowledging v3 informs. The receiver only **listens**, it never queries devices.

## 20. Endpoints (inventory agent)

**Inventory tab › Endpoints (agent)** is for domain / in-house IT: install the **agent** (a small background service) on Windows /
Linux computers and each one sends its **inventory** to a computer running tNetKit (the **collector**). No inbound port on the
endpoints, no domain admin account for remote queries.

**What the agent sends:** host name, domain / workgroup, signed-in user, manufacturer / model / serial number, CPU, RAM, BIOS,
operating system & build, drives (size, free space), network adapters (IP, MAC), installed software (name, version, publisher),
installed updates, antivirus, firewall, BitLocker, UAC, Remote Desktop, SMBv1, pending restart, local administrators, local accounts,
shared folders, **disk health (S.M.A.R.T.)** – read-only, same assessment as tFolderAudit › Disk health (Windows: the agent runs as a
service so it can read it; Linux: needs smartmontools, run as root). The agent does **not** collect keystrokes, screenshots, file contents, browsing history or passwords. **Inform
employees** before deploying (GDPR / local privacy law) – preview exactly what is sent with `tNetKit-cli --inv-collect`.

**Security:** each collector has an **enrollment token**. The agent compresses the report, encrypts it with AES-128 and signs it
with HMAC-SHA256 using keys derived from that token; the collector rejects a wrong token / signature (401), a clock off by more than
15 minutes or a replayed report (409), sources outside the allowed list (403) and more than 20 requests / minute / IP (429). The
transport is HTTP (default port **8770**) with application-layer encryption – the content is unreadable on the wire, but keep the
collector on the internal network / VPN.

**Turn on the collector**

1. Click **Settings…** – port, listen address, **allowed sources** (empty = any private IP), view / copy / **create a new token** (a
   new token makes every old agent fail until it is reinstalled).
2. Click **START RECEIVING**. On Windows click **Open firewall ports** (asks for admin rights once, Domain / Private networks only).
3. The collector runs while the app is open (also minimised to the tray). To run it all the time on a server: `tNetKit-cli
   --collector`, or `--agent` (when enabled in Settings). On a NAS / Linux server with Docker: `docker compose up -d` with the
   `Dockerfile` + `docker-compose.yml` shipped with the source (collector + device log receiver, data in `./data`) – Command-line
   guide section 5.

**Install the agent – click Agent kit…**: pick the collector address, site and send interval (default 240 minutes, ±10% so
computers do not all send at once). It shows the commands for one computer; **SAVE KIT** creates a folder with:

- `install-agent.ps1` / `uninstall-agent.ps1` – install / remove on one computer (as administrator); copies to *Program
  Files\tinsoftware\tNetKit Agent*, creates the Windows service **tNetKitAgent** (restarts on failure) and writes the settings to a
  registry key readable only by administrators & SYSTEM.
- `tnetkit-agent.wxs` + `build-msi.cmd` (WiX Toolset 3) / `build-msi.sh` (wixl) → `tNetKit-agent.msi`. Silent install:
  `msiexec /i tNetKit-agent.msi /qn SERVER=192.168.1.10 TOKEN=<token> SITE=HQ INTERVAL=240`. MSI upgrades keep the values.
- `gpo\tNetKit.admx` + `en-US`, `vi-VN` – Group Policy template: **Administrative Templates › tinsoftware › tNetKit Agent**
  (collector, token, site, interval). GPO policy wins over MSI values / `agent.json`.
- `linux/` – `install-agent.sh` + systemd service `tnetkit-agent.service`.

**Domain-wide deployment:** build the MSI → copy the ADMX / ADML files to *SYSVOL\…\Policies\PolicyDefinitions* → a GPO
*Computer Configuration › Policies › Software Settings › Software installation* pointing to the MSI (UNC path) → set collector /
token / site under Administrative Templates per OU. Endpoints install the MSI at their next restart.

> ⚠️ With MSI / GPO the token in the registry is readable by local users (install-agent.ps1 restricts it) – use only in a trusted
> domain; if the token may have leaked, **Create new token** and update the GPO.

**Endpoint list:** host name, site, user, operating system, IP, last report, status. Filter by text (also software names, serial
numbers), site and status. Select a computer to see its **status**, the **full inventory** and **recent changes**. ☰ button (or
right-click the list): export CSV, copy details, remove a computer from the list, open the data folder (`endpoints/`).

**Working with tFolderAudit** (tinsoftware's folder size & permission audit app – https://tinsoftware.net/app/tfolderaudit): the
Windows agent reports SMB shares (hidden `$` shares skipped); from ☰ / right-click:

- **Open this computer's shares in tFolderAudit** – scans `\\host\share` and opens the Permissions tab (several shares → one tree).
- **Find large folders on a nearly full drive** – for a drive below the free-space threshold, opens `\\host\C$` on the Largest files
  tab (administrative shares need an administrator account on that computer). The low-disk alert mentions this action too.
- **Scan all listed shares** / **Export shares for tFolderAudit…** (CSV whose first column is `\\host\share` – saved as a source set).

tNetKit looks for tFolderAudit next to tNetKit, in `..\tFolderAudit`, the Explorer menu *Scan with tFolderAudit*, Program Files, PATH
or the `TNK_TFA` variable; if it is missing you can download it or pick the file (remembered). tNetKit only starts tFolderAudit
with arguments and never reads its data.

**Status & alerts** (Settings… › Alerts, sent through the channels from section 14): free disk below N% (critical below 5%), no
updates for N days, pending restart, antivirus off / outdated signatures, firewall off, UAC off, SMBv1 on, laptop without BitLocker,
**disk Needs attention / Bad** (S.M.A.R.T.), **offline** (no report for more than N hours). **Changes** between two reports are written to `endpoints/changes.jsonl`:
administrators added / removed (added = critical), RAM / CPU / model / serial changed, OS changed, software installed / removed (only
alerted when *Also alert on software installs / removals* is on), new endpoint enrolled.

**Multiple sites:** run one collector per site and fill in **Site name**, **Central collector** and **Central token** in Settings….
The branch collector checks and alerts locally, then relays every report to the central one (queued in `endpoints/outbox/` while
the link is down, retried every minute). The central collector sees every computer and filters by site.

**Web view:** `--serve` adds a read-only **/endpoints** page (grouped by site) and **/api/endpoints** (JSON); AI assistants read
it through the MCP tool `endpoints`. Starting / stopping the collector, creating a token, saving a kit and removing computers are
written to `audit.log`.


## 21. Pro license

tNetKit shares the tKit license system with tFolderAudit and tVideoAuto. **The first run starts a 30-day Pro trial** – no sign-up.
When the trial ends, PRO features lock; the free part keeps working and no data is lost.

**Always free:** network scan, device inventory, network map, all diagnostic tools, MAC lookup, This computer, security check,
device logs, history & comparison, reports, MCP for AI assistants, the web dashboard on this computer (127.0.0.1), the inventory
collector for up to 10 endpoints, connection monitoring for up to 5 targets, agent installers (MSI / GPO).

**PRO features** (marked **· PRO** in the app):

| Feature | Free edition when locked |
|---|---|
| Send alerts via Telegram / email / webhook | Alerts are still written to `alerts.log` and shown in the app, just not sent out |
| Scheduled automatic scans (in the app, `--agent --target`) · periodic clock-skew checks (section 35) | Manual scans / checks; `--agent` still runs monitoring, log receiver, collector |
| Uptime monitoring beyond 5 targets | Only the first 5 targets are checked; no new targets |
| Inventory collector beyond 10 endpoints | Existing endpoints keep reporting; new ones are rejected (the agent says *activate Pro on the collector*) |
| Multiple sites (relay to a central collector) | No relaying; reports stay at the site |
| Web dashboard for other computers on the network (`--serve --bind`) | View on this computer only |
| Unbranded report (no tNetKit name / logo – section 10, `--clean`) | Reports still export in full, with tNetKit in the header and footer |
| Connection quality tests over 1 hour / continuous (section 22) | Manual tests up to 1 hour |
| Read all switches at once & wire the map by several switches (section 23) | Read one switch at a time, look up one device, wire the map by 1 switch |
| IP address management for multiple networks / branches (section 24) | One network |
| Network handover pack (section 26, `--handover`) | Regular HTML report |
| Expiry tracking above 10 items (section 28) | First 10 items tracked; no new items |
| Traffic from many exporters + hourly summaries (section 31) | 1 exporter, live view |
| Config backup above 3 devices (section 33) | Existing devices still get new versions; the 4th device is refused |
| Data usage per app (history) & network activity alerts (section 18, `--net-usage`, `--net-apps --record`) | Real-time bandwidth per app; nothing recorded, no alerts |
| Recurring sleep / wake schedules & Wake-on-LAN schedule (section 18, `--power-add --days`, `--wol-schedule-add`) | One-time schedules; manual Wake-on-LAN |
| Scheduled Internet speed tests & below-plan alerts (section 36, `--speed-schedule`, `--speed-run-due`) | Manual tests, history, report |
| Vulnerability matching for all devices at once, daily check & new KEV CVE alerts (section 37, `--cve-all`, `--cve-auto`) | Check one device at a time |

**Activation:** **About › Activate Pro** (or Settings › License & updates › Activate Pro…; **Buy a license** opens the plans & pricing page):

- **Short key** `TNK-XXXX-XXXX-XXXX-XXXX` → **Activate** (needs Internet; the server counts seats for your plan).
- **Long code** `TNK1-…` or **Open .lic file…** – activates without Internet.
- No Internet on this computer: click *No Internet on this computer?* to open the activation page (with the machine ID) on another
  device, get a long code / .lic file and bring it over. **Copy machine ID** when you need support.
- **Remove key from this computer** – an online key gives the seat back for another computer.
- **Buy / renew Pro** opens the purchase page on tinsoftware.net. Annual plans lock PRO features when they expire; perpetual plans
  keep working and get new versions up to the date on the key.

Command line: `--license` (status, exit code 2 when locked) · `--activate <key | file.lic>` · `--deactivate`. Commands that need a
PRO feature while locked return **exit code 4**. Activating / removing a key is written to `audit.log`. The key is stored in
`license.lic` in the data folder (environment variable `TNK_LICENSE` = key or file path – handy on servers).

## 22. Connection quality

**Monitoring › Connection quality** answers the most common question: *is the flaky connection our network or the ISP?*
tNetKit measures **three segments at once**, once per second:

| Segment | Auto target | A fault here means |
|---|---|---|
| **Local network** | this computer's router (gateway) | weak Wi-Fi / channel overlap, cabling, switch port, overloaded router |
| **ISP access link** | the ISP's first hop (found by traceroute) | modem / ONT, fiber, access link |
| **Internet** | 1.1.1.1 | international route, the target |

1. Leave a target blank = auto; type an IP to measure another host, or `IP:port` to measure TCP handshake time (when the target blocks ping).
2. Pick the **duration** (1 minute – 24 hours, or *Continuous* in the background) → **START**. Test while the network is flaky.
3. **Timeline**: each cell is a time slice – green good · yellow fair · orange poor · red disconnected · gray not measured.
   The **Incidents** table lists each outage / latency spike with time, duration and the **segment** it was located in.
4. **Fault location – what to do** gives the verdict: inside the local network, on the ISP link, or on the Internet side – with next steps.

Standard metrics: average / min / max / P95 **latency**, **jitter** per RFC 3550, **packet loss** %. Reference threshold
ITU-T G.114 (voice ≤ 150 ms one-way). The ISP hop sometimes *does not answer pings* while the Internet is fine – that is ICMP
rate limiting on the ISP router and is **not** counted as a fault.

**Export report…** creates a printable HTML page (three segments, timeline, incidents) – attach it when calling your ISP. Results
are saved as JSON in the `linequal/` folder; **Open saved result…** to review. This computer has a **Long-term test…** shortcut.
Manual tests up to 1 hour are free; longer / continuous tests over days are **PRO**.

Command line: `--line-quality [--duration 60] [--lan <ip>] [--isp <ip>] [--internet <ip[:port]>] [--label x] [--json] [--report f.html]`.

## 23. Switches & ports

**Inventory › Switches & ports** answers *which switch port is this device plugged into* – no cable tracing.
tNetKit reads switches over **read-only SNMP v2c**: the port list (name, description, status, speed), the **MAC table per port**
(FDB / bridge MIB) and **LLDP neighbors**.

1. On the switch, enable SNMP v2c with a **read-only** community, and LLDP if available.
2. Enter the community in **Settings › Scan** (shared) or per switch in **Add switch…** (the switch's management IP).
   tNetKit **never guesses** communities.
3. Press **Read switch** – the port table shows the device on each port (inventory name, IP, vendor).

**Port roles:** *Access port* = one device plugged in directly; *Uplink port (uplink / trunk)* = many MACs or an LLDP neighbor
switch – devices behind it sit on another switch. The location found shows in the **Switch port** column of the results table and
the **Connection point** row of the Device details pane.

**Map by switch port:** every **Update from last scan** / **Redraw** on the Network map tab uses the switch data already read (the
**Wire on the map** button does it now): Router → subnet → **switch** → the device on each port (link label = port name), switches
linked via LLDP. **An uplink port with many MACs and no LLDP** → a **Switch · <port name>** node (an unmanaged switch or one not read
via SNMP, e.g. a floor switch) with the devices behind it hung below. One switch is always **free**; reading every switch at once
and wiring by several switches is **PRO**.

**Router / firewall:** a device with no switch MAC table (BRIDGE-MIB) is treated as a **Router** – tNetKit reads its ARP table
(IP-MIB) to see which interface each device is on; routers are not used to wire the map (ARP is layer 3, not a cable).

**Can't read it?** tNetKit asks twice (waits up to 3 seconds) and reports the actual cause:
- *The device reports UDP port 161 closed* – SNMP is off, or only enabled on another network / VLAN.
- *No answer (silent)* – wrong community, the device **only allows certain manager IPs** (e.g. DrayTek: *Manager Host IP* /
  *Default Host IP/Mask*, *Access Control*; Cisco: community ACL), SNMP v2c off, or a firewall blocks UDP 161. Add the IP / range
  of the computer running tNetKit to the allowed list.
- Change the default `public` community, **remove / disable the write community** (*Set / private*) and turn off SNMPv1 –
  tNetKit only needs read access.

Command line: `--switch-ports <switch ip> [--community x]` · `--switch-ports --mac <MAC>` (which port a device is on) ·
`--add <ip>` / `--del <ip>` · `--all` (PRO) · `--json`.

**Port health & PoE.** Every **Read switch** also reads the error counters (still read-only SNMP) and compares them with the previous
read (`swhealth.json`): a **Health** column (*Good* green · warning orange · critical red · *(i)* = info) and a **PoE** column
(*On · class n* · *Fault* · *Off*) in the port table; the **Issues** pane below lists each issue with its **cause, fix and basis**.
The page re-reads every **15 minutes** while the app is open (one switch free; every switch is PRO like *Read every switch*).

| Check | Source (MIB) | Threshold / basis |
|---|---|---|
| CRC / FCS errors, input errors increasing between two reads | EtherLike-MIB (RFC 3635) `dot3StatsFCSErrors` + `AlignmentErrors`; otherwise IF-MIB (RFC 2863) `ifInErrors` | ≥ 10 errors **and** a rate ≥ 10⁻⁶ of frames = **warning** (IEEE 802.3 requires a bit error rate ≤ 10⁻¹⁰ ≈ 1 errored 1518-byte frame per 800,000); ≥ 0.1 % = **critical** (loss at this level clearly cuts TCP throughput – Mathis 1997) |
| Late collisions increasing | `dot3StatsLateCollisions` | any increase = **critical** – impossible on a full-duplex link: duplex mismatch or an over-length cable |
| Half duplex | `dot3StatsDuplexStatus` = half | **warning** – usually the other end forces speed (auto-negotiation can detect speed but not duplex → half) |
| Abnormally low speed | `ifHighSpeed` ≤ 100 Mb/s on a gigabit port | was ≥ 1 Gb/s and dropped = **warning** (1000BASE-T needs all 4 pairs, 100BASE-TX only 2 → one broken / poorly contacting pair); always 100 Mb/s = info (100 Mb/s-only device?) |
| Flapping | `ifLastChange` changed between two reads | 1–2 times / 24 h = **warning**, ≥ 3 = **critical** (several changes between two reads count as one) |
| Output errors / discards | `ifOutErrors` · `ifInDiscards` | output errors ≥ 10 = warning; discards ≥ 0.1 % = info (congestion / VLAN / storm-control – not cabling) |
| Per-port PoE | POWER-ETHERNET-MIB (RFC 3621) `pethPsePortDetectionStatus` · `PowerClassifications` | *fault* / *otherFault* = **critical** |
| PoE budget | `pethMainPsePower` · `ConsumptionPower` · `UsageThreshold` | usage ≥ the device threshold (**90 %** if unset) = warning, ≥ 100 % = critical |

The first read only has cumulative counters (info) – read again to see whether errors **are increasing**. Switches without EtherLike-MIB
/ PoE simply hide that part. Issues at warning level or above raise a **Switch port health** alert (section 14 – sending outside is PRO
like every alert), re-sent only when the set of issues changes. The network handover document lists the issues of the latest read. Browser
extension: select a switch IP (or open the switch's admin page) → *Switch port health* (reads the saved result, never queries the switch).

Command line: `--switch-health <switch ip> [--community x] [--interval seconds]` (read twice N seconds apart to see increases at once) ·
`--switch-health` (saved results) · `--all` (PRO) · `--json` · `--alert`; exit code 6 = issues found. MCP: `switch_health`.

## 24. IP addresses

**Inventory › IP addresses** is an IP address management (**IPAM**) grid per network: one cell per address, colored by state –
**In use** · **Offline (known)** · **DHCP scope** · **Reserved** · **Free** · **IP conflict** · network / broadcast address.
Data comes from the current scan + inventory + scan history; no need to type addresses in.

- **Add network…** – CIDR (e.g. `192.168.1.0/24`) + a friendly name. The first network is free; **multiple networks / branches** are **PRO**.
- **DHCP scope…** – the range the router / DHCP server hands out (*DHCP scope / pool*), see the router's admin page.
- **Reserve…** – mark an IP for a device to be installed / a static IP, with a note (green – your data). Not the same as a
  *DHCP reservation* on the router: a reservation here is a tNetKit note and does not change the router.
- **IP conflict** – the same IP seen with different MACs across scans: two devices with the same static IP, or a static IP inside
  the DHCP scope. Change one device's IP, then reserve it.
- **FIND FREE IP** – suggests IPs nobody uses, outside the DHCP scope, not reserved, never seen; **re-checked with ping + ARP**
  before suggesting, and the chosen one is copied to the clipboard. Also on a device's context menu (*Find a free IP near this
  device*) and the **Pick a free IP…** button in the Set IP / DNS dialog (This computer).

Command line: `--ip-plan [<CIDR>]` (summary) · `--free [5] [--near <ip>]` · `--dhcp <from-to>` · `--reserve <ip> --note x` ·
`--unreserve <ip>` · `--name x`.

## 25. Wi-Fi

**This computer › Wi-Fi › Nearby** reads nearby Wi-Fi networks through this computer's Wi-Fi adapter (a **passive** survey – listen only,
no connecting, no admin rights): SSID, BSSID, **channel**, **band** 2.4 / 5 / 6 GHz, **channel width**, **signal in dBm**, security.

- **Channel chart**: each access point is a trapezoid covering its exact spectrum; the dashed **-67 dBm** line is enough for video calls.
- **Analysis** lists findings and fixes: **co-channel** networks (must take turns to transmit, lower throughput), **adjacent-channel
  overlap** (worse interference; on 2.4 GHz use only channels **1, 6, 11**), 40 MHz on 2.4 GHz, weak signal (below -72 dBm),
  open / WEP / WPA-TKIP networks, 2.4 GHz only, hidden SSIDs – plus the **least congested channel** right now.
- **Room-by-room survey**: carry the laptop to each room and press **Record this room…** – tNetKit stores the connected network's
  signal there and rates it Good / Fair / Weak / Very weak. The room table shows where an extra access point is needed.

Windows reads via the WLAN API (*WLAN AutoConfig* service), Linux via `nmcli` (dBm estimated from signal %, marked ~). The macOS build cannot read Wi-Fi yet.
Command line: `--wifi [--json] [--room <room name>] [--survey-clear]`.

## 26. Labels & handover pack

**Print labels** (**Print labels…** in Inventory, a device's context menu in the results table or on the map):

- **Device labels** – name (your inventory name), IP, MAC, vendor, switch port (section 23), **asset tag** (e.g. `TS-0001`) and a
  **QR code** holding that information – scan it with a phone to identify the device.
- **Cable & port labels (TIA-606)** – cable ID = *location – rack – patch panel – port* (e.g. `F2-R1-PP1-07`), 2 labels per cable
  (**End A** at the patch panel, **End B** at the wall outlet / device) to trace back from the outlet to the rack.
- **Label size**: 62 × 29 mm tape (label printer), A4 sheet 3 × 8 labels 70 × 37 mm, 38 × 25 mm cable wrap.
  **SAVE & PRINT** creates an HTML page; print from the browser at 100% scale, no margins, headers / footers off.

**Network handover pack · PRO** – a new format in the **Export report** dialog (section 10): one document for whoever takes over
the network, with every report section + **network structure** (NAT, VPN, path to the Internet – section 17), **IP addresses**
(DHCP scope, reservations, conflicts), **switches & ports**, **Wi-Fi** + room survey, the latest **connection quality** test, **scan
history** and a **Handover information** table to fill in by hand (ISP, public IP, admin pages, config backups, licenses, handed
over / received by). The pack **contains no passwords** – rows that need an account just say *(password manager)*.

Command line: `--labels --out f.html [--sheet tape|a4|wrap] [--tag TS-] [--no-qr] [--ip a,b] [--cable R1-PP1 --range 1-24 [--site F2]
[--one-end]] [--clean]` · `--handover f.html [--target <range>] [--title x] [--org x] [--author x] [--clean]` (PRO).

## 27. Saved Wi-Fi

**This computer › Wi-Fi › Saved** lists the Wi-Fi networks **this computer** has joined (Windows / NetworkManager Wi-Fi profiles):
network name, security (WPA3 / WPA2-Personal, 802.1X enterprise, open, WEP), auto-connect, hidden network, random MAC, date saved,
**last connected**, number and total time of connections (Windows reads the *WLAN-AutoConfig* event log), plus a **security rating**
(open / WEP / WPA-TKIP network, open network set to auto-connect…).

- **Show password** / **Copy password** – the password is masked, **re-masked after 30 seconds**, and the clipboard is cleared after
  30 seconds. All-user profiles on Windows may need admin rights (UAC each time – or click **Run as administrator** in the header
  to stop the prompts). If it can't be read, a dialog explains why (e.g. an 802.1X network that signs in with an account has no
  shared key). The password is **never** written to `audit.log`,
  JSON, reports, the command line or MCP.
- **Print Wi-Fi card…** – a guest Wi-Fi card: network name, password and a **QR code** (standard `WIFI:T:WPA;S:…;P:…;;` – a phone
  camera joins the network). Card, table tent (folded) or A4; clean report option (PRO).
- **Forget network** – removes the profile (confirmation dialog showing the exact `netsh wlan delete profile` / `nmcli connection delete` command).

Command line: `--wifi-profiles [--json]` (no passwords) · `--wifi-card <network> --out card.html [--kind card|tent|a4]`.

## 28. Expiry

**Monitoring › Expiry** reminds you before things expire:

- **ADD** – a single **Domain / address** box; tNetKit **reads the expiry dates itself**, no dates to type. E.g. `vpn.example.com` →
  two items: the **TLS certificate** of `vpn.example.com` (TLS handshake, expiry date, issuer) and the **domain registration**
  `example.com` (RDAP – RFC 9083). An IP (`192.168.1.20:8443`) only has a certificate. `.vn` domains have no public RDAP yet →
  add them with **Manual…**.
- **Manual…** – device warranty, software licences, Internet / hosting subscriptions, `.vn` domains… (you enter the date).
- **From last scan** adds the certificate of every device with port 443 / 8443 open.
- The **View details** button (magnifier) opens **Tools › SSL/TLS** or **WHOIS** for the selected item; the other way round, both
  tools have a **Track expiry** button that adds the item here.

Status: valid · expiring (within the warning days, default 30) · urgent (≤ 7 days) · expired. The app re-checks every 12 hours while
open and raises alerts (sent out as in section 14). **Export .ics** (iCalendar RFC 5545) opens in tVietCalendar, Google Calendar,
Outlook – with reminders. The free edition tracks up to **10 items**; more is PRO.

Command line: `--expiry [--check] [--json] [--warn 30] [--ics f.ics] [--alert]` · `--add <domain|address>` (certificate + domain) · `--add-tls <host[:port]>` · `--add-domain <domain>` ·
`--add-manual <name> --date <dd/mm/yyyy>` · `--del <id>`. `--check` returns **exit code 6** when an item is expiring / expired.

## 29. Printers & UPS

**Monitoring › Printers & UPS** reads status over **read-only SNMP** (the community you enter – never guessed, nothing is
written to the device):

- **Printers** (Printer MIB, RFC 3805): toner / drum / waste toner levels (% bars), page count, active errors (out of paper, jam,
  cover open…).
- **UPS** (UPS-MIB, RFC 1628; APC UPSes also via PowerNet-MIB): on mains / **battery** / bypass, battery %, **minutes remaining**,
  load %, input voltage, temperature, replace battery.

**Add** (IP, type, community – leave empty to use the shared community in Settings › Scan) or **From last scan** (printers and APC,
Eaton, Vertiv, CyberPower… UPSes found while scanning). The app re-reads every 10 minutes while open; toner below 10 %, paper jam, UPS
on battery and low battery raise alerts.

Command line: `--device-health [<ip>] [--community x] [--kind printer|ups] [--add] [--del] [--json] [--alert]` – exit code 6 on
errors / warnings, 2 when it cannot read (wrong community, SNMP off).

## 30. Rogue DHCP & access points

**Security › Rogue DHCP & APs** checks **passively** (no unusual packets, no admin rights):

- **Rogue DHCP server** – compares the DHCP server that gave this computer its IP with the approved list. Usually a Wi-Fi router
  plugged in through its LAN port, a VM with NAT… handing out wrong IPs / gateways.
- **Unknown access point / evil twin** – an unapproved AP (BSSID) broadcasting **your network name**; the same name with weaker
  security (open / WEP / WPA) is a sign of a fake network.

The first time, on a network that works normally, click **Approve all** (treat the current DHCP server and every AP you see as yours);
after installing a new AP, select its row and **Approve AP**. **Watch…** edits the watched network names, valid DHCP servers and
approved APs. Once something is approved the app re-checks every 15 minutes and alerts on new findings.

Command line: `--rogue [--approve] [--approve-ap <bssid>] [--ssid <name>] [--no-wifi] [--json] [--alert]` – exit code 6 on serious findings.

## 31. Traffic

Two ways to see **who uses the bandwidth**, neither captures packets nor needs admin rights:

- **Per switch port (SNMP)** – in **Device inventory › Switches & ports** click **Traffic**: reads IF-MIB counters (ifHCIn/OutOctets)
  every 10 seconds; the **In / out** column shows each port's rate (with % when ≥ 10 % of port speed) and receive errors.
  Command line `--switch-ports <ip> --traffic [seconds]`.
- **Network-wide (NetFlow / IPFIX / sFlow)** – **Monitoring › Traffic**: routers / switches / firewalls send flow statistics to this
  computer. Click **Start receiving** (UDP 2055 for NetFlow v5 / v9 and IPFIX, UDP 6343 for sFlow – change in **Settings…**),
  **Open firewall port** if needed, then point the device at this computer's IP (Cisco `ip flow-export destination <IP> 2055`,
  MikroTik *IP › Traffic Flow*, pfSense / OPNsense softflowd, sFlow-capable switches). The page shows a 60-minute chart, **top
  senders / receivers**, **conversations**, **applications** (protocol / port) and exporters.

The free edition accepts **1 exporter** with a live view; PRO accepts many and keeps hourly summaries (`flows/flow-YYYY-MM-DD.jsonl`).
Command line: `--flow-collector [--seconds 60] [--netflow-port 2055] [--sflow-port 6343] [--json]` · `--send-flow <ip[:port]>` (test packet).

## 32. LAN speed test

**Tools › LAN speed test** measures the **real throughput** between two computers running tNetKit (NIC, cable, switch, Wi-Fi – not the Internet):

1. On one computer (ideally wired to a switch near the router) click **Start test server** (TCP 8771; **Open firewall port** if other
   computers cannot reach it).
2. On the computer to test, enter the server's IP, choose **Both directions / Upload / Download** and the seconds, click **Test**.

The chart shows Mb/s per second, the table keeps this session's runs. The test server only accepts computers in the allowed scope
(section 9), one session at a time, up to 30 seconds per direction. Rule of thumb: a 1 Gb/s port reaches ~ 940 Mb/s; under 100 Mb/s
usually means a cable / port running at 100 Mb/s or a duplex mismatch.

The **Wi-Fi room survey** (section 25) has a **Measure LAN bandwidth in this room** option – it records Mb/s ↓ / ↑ per room.

Command line: `--bw-server [--port 8771] [--seconds N]` · `--bw-client <ip[:port]> [--seconds 10] [--mode up|down|both] [--json]`.

## 33. Device config backup

**Device inventory › Config backup** keeps router / switch / firewall configuration backups over time. **Devices send** their config
to this computer – tNetKit **never logs in** to devices and **stores no device passwords**.

1. Click **Start receiving** – a **TFTP** receiver (UDP 69 – write-only, never serves files) and **HTTP PUT** (TCP 8772, with an
   `X-Tnk-Token` key). Change ports / key with the settings button; **Open firewall port** if needed.
2. Click **How to send from devices** for sample commands: Cisco `archive` (sends on every `write memory`), MikroTik (`/export` +
   `/tool fetch` on a schedule), FortiGate `execute backup config tftp`, HPE / Aruba `copy running-config tftp`, Linux / OpenWrt `curl -T`.
3. Devices with only a web UI (pfSense, home routers…): download the backup, then **Import file…**.

Each device (by IP) keeps a **new version whenever the content changes** – lines that change by themselves (Cisco *Last configuration
change*, RouterOS *by RouterOS*…) do not count. Select a version to see the **changes since the previous one** (`-` removed, `+` added)
or the whole content; **Mask passwords / keys** is on by default (passwords, SNMP communities, pre-shared keys). **Save** writes the
original to a file for restoring to the device. A changed config raises an alert (section 14). Files live in `configs/<ip>/` in the
data folder – treat that folder as confidential.

TFTP has no encryption or authentication: only enable it on a trusted management network. The receiver only accepts addresses in the
allowed scope (section 9). The free edition keeps up to **3 devices**; more is PRO.

Command line: `--cfg-server [--tftp-port 69] [--http-port 8772] [--seconds N]` · `--cfg-list [--json] [--changes]` ·
`--cfg-diff <ip|name> [--from n] [--to m]` · `--cfg-import <ip|name> <file> [--name x]` · `--send-cfg <ip[:port]> <file>` · `--cfg-howto [ip]`.

**Standards score.** The **Standards score** view (and the **Score** column in the device / version lists) analyses **existing backups** –
tNetKit never connects to the device. The configuration family is detected automatically: **Cisco IOS / IOS-XE** and IOS-like syntax,
**MikroTik RouterOS** (`/export`), **HPE / Aruba ProCurve** (ArubaOS-Switch), **Juniper** in `set` form (`show configuration | display set`);
other families (FortiOS, hierarchical `{ }` Junos…) report *not supported*. Each rule shows its **severity** (high · medium · low · info),
**evidence** (line number + configuration line – passwords / communities always masked), a **sample fix** and **references**: the CIS
Benchmark section group (group name only; RouterOS / ProCurve have no CIS Benchmark → the vendor's security guide) + NIST SP 800-53 Rev. 5
controls (e.g. AC-17 remote access, AU-2 / AU-6 logging, IA-5 passwords, CM-7 least functionality, AU-8 / SC-45 time sync).

Rules: Telnet / HTTP management enabled · SSH v1 · SNMP community *public* / *private*, write access, v1 / v2c without an ACL · no NTP ·
no syslog · `enable password` / type 7 / clear-text / MD5 passwords · no banner · management sessions never time out · no AAA / RADIUS /
TACACS+ · management IP restriction · unneeded services (small-servers, finger, FTP, proxy, UPnP…) · RouterOS without an *input* drop rule,
open DNS · CDP / LLDP on external ports (info). Some vendor defaults **do not appear** in a backup (RouterOS `/export` only writes non-default
values, ProCurve enables Telnet by default) – tNetKit relies on those defaults and says so in the evidence.

**Score 0–100** = weighted share of rules passed (high 10 · medium 5 · low 2 · info 0); any failed high rule caps it at **74** – **grade**
A ≥ 90 · B ≥ 75 · C ≥ 60 · D ≥ 40 · F (same scale as Security check). The score of each version shows whether the configuration improves or
degrades over time; the network handover document has a score table for the latest version of each device.

Command line: `--cfg-audit [<ip|name|file>] [--versions 10] [--pass] [--json]` (any file – no backup needed; exit code 6 = failed high
rules, 2 = not supported). MCP: `config_audit`.

## 34. Email domain check

**Tools › Email domain** (Diagnostics group) checks a domain's email setup against public standards – enter a **domain** or an
**email address** (the part after `@` is used), add the **DKIM selector** if you know it, click **Check**. The result: a **score 0–100,
grade A–F**, one score card per area, a findings table with levels (**Good · Information · Should fix · Error**) and a detail pane with
the **fix / suggested record** – **Copy fix** to paste it into your DNS management page.

| Area | Checks | Standard |
|---|---|---|
| MX | MX present, preference; no MX → implicit MX = A record; **Null MX** `0 .`; MX pointing to a **CNAME** (should fix); MX that is an **IP address** (non-standard); MX that does not resolve | RFC 5321 §5.1, RFC 7505, RFC 2181 §10.3, RFC 1035 |
| SPF | exactly **one** `v=spf1` record; syntax (ip4 / ip6 / unknown mechanisms); **≤ 10 DNS lookups** including nested includes; **≤ 2 void lookups**; `+all` (error) / `?all` / missing `all` (should fix); `ptr` not recommended; record > 450 bytes | RFC 7208 §4.5, §4.6.4, §5.5, §3.4 |
| DKIM | tries your selector + a list of common ones (google, selector1, selector2, default, k1, mail…); key length **RSA < 1024 bits = error**, < 2048 bits = should fix; Ed25519; revoked keys; testing mode `t=y` | RFC 6376, RFC 8301 §3.2, RFC 8463 |
| DMARC | `p=none` (monitoring only) / `quarantine` / `reject`; `pct`; `rua` / `ruf` (and the authorisation record for reports sent to another domain); `sp`; `adkim` / `aspf` alignment; subdomains using the organizational domain's DMARC | RFC 7489 §6.3, §6.6.3, §7.1 |
| MTA-STS | `_mta-sts` TXT (`v=STSv1; id=…`) + fetches the policy `https://mta-sts.<domain>/.well-known/mta-sts.txt` (HTTPS only, no redirects); `mode` enforce / testing / none; `max_age`; your real MX hosts listed in the policy's `mx:` | RFC 8461 |
| TLS-RPT | `_smtp._tls` TXT (`v=TLSRPTv1; rua=…`) – needed alongside MTA-STS | RFC 8460 |
| BIMI | `default._bimi` – information only (brand logo, requires DMARC quarantine / reject) | – |

DKIM selectors are chosen by the mail service and cannot be listed via DNS: open a sent message → `DKIM-Signature` header → the `s=`
tag is the selector. The tool only reads public DNS records (via this computer's DNS server) and fetches the MTA-STS policy over HTTPS –
it sends no mail and probes no mailboxes. Browser extension: select text / right-click a page › **Email domain check** (section 8 › Browser).

Command line: `--email-check <domain|email> [--dkim <selector,…>] [--server <ip[:port]>] [--json]` (exit code 6 = something to fix) ·
MCP `email_domain_check`.

## 35. Clock skew & NTP

**Tools › Clock skew & NTP** (Local network group) measures the clock of **this computer** and of your **devices** with an NTP client
packet (RFC 5905, mode 3, UDP 123): **offset**, **delay**, **stratum**, upstream source (**refid**), **leap indicator**, **root dispersion**.

- **This computer**: compared with public **reference servers** (default `pool.ntp.org`, `time.cloudflare.com` – editable, e.g. an
  internal time server when outbound UDP 123 is blocked) → the line *This computer is … SLOW / FAST*.
- **Devices**: enter IPs, names or ranges (e.g. `192.168.1.1, 192.168.1.0/24`) and click **Test**; the **Skew vs. UTC** column is the
  device's offset minus the reference offset. **Devices from last scan** sends one NTP packet to the devices of the latest scan and
  lists the ones that answer.
- Only addresses within the allowed scope are measured (section 9); every measurement is written to `audit.log`. An NTP packet is a
  light probe (48 bytes per host).

| Threshold | Meaning | Source |
|---|---|---|
| 128 ms | NTP starts *stepping* the clock instead of slewing – check the time source (**Warning** level) | RFC 5905 (STEPT) |
| 30 seconds | OTP / two-factor codes often fail – **default alert threshold** (change it in **Threshold**) | RFC 6238 §5.2 |
| 5 minutes | Kerberos rejects it – domain logon, shared folders, Exchange fail | RFC 4120, Microsoft default |
| 1000 seconds | ntpd will not correct it by default – set the time manually once | RFC 5905 (PANICT) |
| root distance > 1.5 s | upstream time source is unreliable | RFC 5905 (MAXDIST) |
| stratum 16 / leap 3 | server **not synchronized** (**Critical** level) | RFC 5905 §7.3 |

**Auto-check every … min** (PRO – same rule as scheduled scans) re-measures the targets above (empty = this computer only) while the
app is open, and `--agent` reads the same settings (`ntp.json`); skew ≥ threshold or an unsynchronized device raises a **Clock skew &
NTP** alert (section 14, at most once a day per device, with a notice when it is back on time). Fix: point the device at a trusted NTP
server (router / domain controller / `pool.ntp.org`), allow outbound UDP 123 for that server, check the time zone and the CMOS / RTC battery.

Command line: `--ntp [<target,…>] [--ntp-ref <server,…>] [--ntp-port 123] [--threshold <seconds>] [--ntp-devices] [--ntp-watch] [--alert] [--json]`
(exit code 6 = skew / unsynchronized, 3 = out of scope) · MCP `ntp_check`.

## 36. Scheduled Internet speed tests

**Monitoring › Internet speed** measures your real Internet speed against the **plan** your ISP sold you, repeatedly through the day,
so you have evidence of *when the line slows down* – then exports a report to send to your ISP.

1. Click **Plan & schedule…** → enter the plan's **download / upload** speed (Mb/s), ISP / plan name, subscriber ID (printed in the
   report only) and the **threshold** (default **80%** of the plan – how the FCC *Measuring Broadband America* counts "meets the plan").
2. **TEST NOW**: about 25 seconds – **idle latency**, then **download** and **upload** (4 parallel HTTP(S) streams, 10 seconds per
   direction each), measuring **latency under load** while the line is busy. Cards show Mb/s and % of plan; the *30 days* card is the
   share of tests meeting the threshold.
3. **Schedule** (PRO): every 1 / 2 / 3 / 6 / 12 / 24 hours, plus **every hour during peak hours 19–23h** (the FCC peak window). The
   schedule runs while tNetKit is open (or `--agent`, or Task Scheduler / cron calling `--speed-run-due` every hour). **Two tests in a
   row below the threshold** → alert (section 14).
4. **By hour of day chart**: blue bars download, purple bars upload (average % of plan), red dashes the threshold, yellow the peak window.
5. **Export report…** (printable HTML – print to PDF from the browser): % of tests meeting the threshold **by time slot** (night ·
   morning · afternoon · peak), the list of tests below the threshold, **latency / jitter / packet loss** from the latest 3-segment
   connection quality test (section 22) and a pre-filled **Message to your ISP**.

Method: real data transfer over HTTP(S) to a `speed.cloudflare.com`-style test server (`__down?bytes=` · `__up` – changeable in
**Plan & schedule…**), parallel streams, TCP ramp-up excluded (in the spirit of **RFC 6349**). **Latency under load** is measured on a
separate connection while the line is busy (**IETF draft-ietf-ippm-responsiveness**, with RPM = 60,000 / latency in ms). Added latency
under load (*bufferbloat*): under 30 ms good · 30–100 ms fair · over 100 ms poor (video calls / games stutter while someone downloads) –
tNetKit's thresholds, based on ITU-T G.114. Test from a computer **wired** to the modem; Wi-Fi results may be lower because of the signal,
not the ISP. Each test uses about *speed × duration* of data (100 Mb/s × 10 seconds ≈ 125 MB per direction) – mind 4G / 5G plans with
data caps. History is kept in `speed/YYYY-MM.jsonl` in the data folder. Manual tests are always free; the **automatic schedule** is PRO.

Command line: `--speedtest [--server URL] [--plan 100/50] [--streams 4] [--seconds 10] [--json]` (code 6 = below threshold) ·
`--speed-history [--days 30]` · `--speed-report <f.html> [--days 30] [--clean]` · `--speed-schedule [--every 3] [--peak on|off]` · `--speed-run-due`.

## 37. Published vulnerabilities (CVE)

**Security › Published vulnerabilities** matches the **vendor / model / firmware version** of your routers, switches, cameras, NAS,
printers… against **published vulnerabilities** (CVE) – **public data only**: tNetKit **does not scan for vulnerabilities, send test
packets or exploit anything**.

1. **Add…** a device (pick from the Inventory or enter by hand): type (hardware *h* · operating system / firmware *o* · application *a*),
   vendor, product / model, firmware version (see its admin page / label). tNetKit builds a **CPE 2.3** name
   (`cpe:2.3:o:vendor:product:version:…`) – **editable**; vendor / product must follow the NVD CPE dictionary (look up at nvd.nist.gov ›
   Products › CPE Search).
2. Or **Identify**: reads **SNMP sysDescr** (configured community – never guessed), the **UPnP description**, the **SSH greeting** and the
   **HTTP Server header**, then suggests a CPE (Cisco IOS / IOS XE / ASA, MikroTik RouterOS, FortiOS, JunOS, EdgeOS, Synology DSM, QNAP QTS,
   OpenSSH, Dropbear, lighttpd, nginx, Apache, IIS, Boa, GoAhead, RomPager, Samba…). Read-only, within the scan scope (section 9), logged in `audit.log`.
3. **CHECK NVD**: queries the **NVD CVE API 2.0** (NIST) by CPE, takes the **CVSS v4.0 / v3.1 / v3.0** score, publication date and references,
   and flags CVEs in the **CISA KEV** catalog (*Known Exploited Vulnerabilities* – exploited in the wild). Severity per the FIRST scale:
   critical ≥ 9.0 · high 7.0–8.9 · medium 4.0–6.9 · low < 4.0. Double-click a CVE to open its NVD page.
4. Right pane: **recommendations** – KEV CVEs first (CISA BOD 22-01 sets remediation due dates), update the firmware to the vendor's latest
   release, **replace end-of-life devices** (EoL / EoS – no more patches), meanwhile keep the admin interface off the Internet, disable
   unused services, isolate on a VLAN.

**Device details** (Scan tab) has a **Published vulnerabilities** row – double-click it to open this page (or a pre-filled Add dialog if
the device is not declared yet).

NVD rate limits: without a key 5 requests / 30 seconds (tNetKit waits 6 seconds between requests); with a free **API key** 50 / 30 seconds –
enter it via the settings button; the key is stored locally and never logged. Results are **cached per CPE for 7 days** (configurable);
the KEV catalog is reloaded daily. No result **does not mean safe** (wrong CPE name, NVD not analysed yet) – and a CVE may only affect
some versions / configurations: read each description. Checking one device is always free; **Check all** and the **daily check &
new KEV CVE alerts** are PRO.

Command line: `--cve <cpe | ip | key> [--refresh] [--json]` (code 6 = KEV CVE found) · `--cve-set <ip> --maker x --model y [--firmware z] [--part o]`
or `--cpe <cpe>` · `--cve-identify <ip>` · `--cve-list` · `--cve-all` · `--cve-auto on|off` · `--nvd-key -` (reads the key from standard input).
