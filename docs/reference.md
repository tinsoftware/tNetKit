# Field reference – tNetKit

*Tiếng Việt: [Tra cứu hiện trường](tra-cuu.md)*

A pocket handbook for network technicians: standard figures, installation practice, testing and common faults. Works
offline. Every topic follows the same outline: **pocket card → terms → types & specs → installation / termination → testing →
common faults → related in tNetKit → standards**.

> Figures follow public standards (TIA, ISO/IEC, IEEE, IETF, IANA) – this page only summarises technical values and does not
> reproduce standard texts. Vendor-specific values (devices, transceivers, cable) always follow the vendor's datasheet.

## 1. Copper cabling (twisted pair)

### 1.1 Pocket card

| Category (TIA) | Class (ISO/IEC) | Frequency | Typical speed | Max distance |
|---|---|---|---|---|
| Cat5e | Class D | 100 MHz | 1 Gbps · 2.5 Gbps | 100 m |
| Cat6 | Class E | 250 MHz | 1 Gbps · 5 Gbps · 10 Gbps | 100 m (10 Gbps: only ~37–55 m) |
| Cat6A | Class EA | 500 MHz | 10 Gbps | 100 m |
| Cat7 / Cat7A | Class F / FA | 600 / 1000 MHz | 10 Gbps | 100 m – ISO only, not a TIA category |
| Cat8 (8.1 / 8.2) | Class I / II | 2000 MHz | 25 / 40 Gbps | 30 m (data centre) |

- **100 m = 90 m permanent link + up to 10 m of patch cords** at both ends combined.
- New installations: at least **Cat6**; backbones / Wi-Fi 6E–7 / 4K cameras should use **Cat6A**.
- **T568B** (most common): white-orange · orange · white-green · blue · white-blue · green · white-brown · brown.

### 1.2 Terms

- **U/UTP, F/UTP, U/FTP, S/FTP** – ISO/IEC 11801 shielding codes: before the `/` is the **overall** screen (U = none, F = foil,
  S = braid, SF = both), after it the **per-pair** screen (UTP = none, FTP = foil). Shielded cabling must be **bonded end to end**
  (patch panel bar, outlets, metal-body plugs) – badly grounded shielding is worse than UTP.
- **Solid** conductors – permanent cabling in walls / trays, punched down on keystones & patch panels.
  **Stranded** – patch cords, flexible, higher loss. **RJ45 plugs for solid and stranded wire are different** – the wrong one makes poor contact.
- **AWG** – conductor gauge: 23–24 AWG for permanent cabling; slim 26–28 AWG patch cords only for short runs.
- **Jacket**: CM (general) · CMR (riser) · CMP (plenum) under the US NEC; **LSZH / LS0H** (low smoke, zero halogen – IEC 60332 /
  IEC 61034) for public buildings; the EU uses CPR fire classes (Euroclass B2ca, Cca, Dca, Eca).
- **CCA** (copper-clad aluminium) – cheap but **not standards-compliant**: high resistance, heats up under PoE, breaks easily. Never use it.
- **Permanent link / Channel** – the fixed run (patch panel → outlet) / the whole channel including patch cords at both ends.

### 1.3 Types & specs

| Channel parameter | Limit | Note |
|---|---|---|
| Length | 100 m | 90 m permanent + 10 m patch cords |
| Propagation delay | ≤ 555 ns | measured on the channel |
| Delay skew between pairs | ≤ 50 ns | more → errors at 1 Gbps and above |
| Connections in a channel | up to 4 | patch panel, outlet, consolidation point |

| Ethernet standard | Pairs used | Minimum cable |
|---|---|---|
| 10BASE-T / 100BASE-TX | 2 pairs (pins 1-2, 3-6) | Cat3 / Cat5 |
| 1000BASE-T | 4 pairs, bidirectional | Cat5e |
| 2.5GBASE-T / 5GBASE-T (IEEE 802.3bz) | 4 pairs | Cat5e / Cat6 |
| 10GBASE-T | 4 pairs | Cat6A (Cat6 ≤ 55 m) |
| 25G / 40GBASE-T | 4 pairs | Cat8, ≤ 30 m |

### 1.4 Termination (T568A / T568B)

![A terminated RJ45 (8P8C) plug – colour order for T568A and T568B](img/rj45-t568.svg)

| Pin | T568A | T568B | 10/100 Mbps |
|---|---|---|---|
| 1 | White-green | White-orange | TX+ |
| 2 | Green | Orange | TX− |
| 3 | White-orange | White-green | RX+ |
| 4 | Blue | Blue | – |
| 5 | White-blue | White-blue | – |
| 6 | Orange | Green | RX− |
| 7 | White-brown | White-brown | – |
| 8 | Brown | Brown | – |

- **Straight-through** – the same scheme at both ends (usually B–B). **Crossover** – A at one end, B at the other (legacy
  like-to-like links). Almost all current equipment has **Auto-MDIX**, so a straight cable is enough.

![Straight-through (B–B) and crossover (A–B): which wire lands on which pin](img/rj45-straight-cross.svg)

- TIA lists T568A as the preferred scheme, yet T568B is very common – what matters is **one scheme across the whole site**
  (patch panels, outlets, patch cords).
- **PoE**: Alternative A powers the data pairs 1-2 / 3-6, Alternative B the pairs 4-5 / 7-8; 4-pair PoE (IEEE 802.3bt) uses both.

### 1.5 Installation

1. Keep the twists up to the termination: **≤ 13 mm** untwisted.
2. Installed bend radius **≥ 4 × cable diameter** (UTP); shielded cable ≥ 8 ×.
3. Pulling tension for 4-pair cable **≤ 110 N** (25 lbf) – use a pull string, never jerk.
4. No over-tightened plastic ties, no crushing, no staples – use hook-and-loop ties, trays, conduit.
5. Keep away from power cables, fluorescent lights, motors; where crossing is unavoidable, **cross at 90°** (exact separation per
   TIA-569 / ISO/IEC 14763-2 and whether the tray has a divider).
6. Leave a service loop at the rack and outlet; **label both ends with the same ID** (TIA-606) – e.g. `R01-PP1-24` ↔ `R01-PP1-24`.
7. **Test** (section 1.6) before ceilings are closed / the site is handed over.

**Crimping an RJ45 plug** – use a plug made for the cable (Cat5e / Cat6, solid or stranded) and an 8P8C crimp tool; test only
after both ends are done.

![Four steps to crimp an RJ45 plug](img/rj45-steps.svg)

![Common crimping faults – visible through the clear plug body](img/rj45-faults.svg)

### 1.6 Testing & pass criteria

| Level | Answers | Tool | When |
|---|---|---|---|
| **Verification** | Are the wires on the right pins? | Two-piece cable tester with length | Repairs, quick checks |
| **Qualification** | Will this link run 1G / 10G? | Network tester with speed test | Speed upgrades, intermittent faults |
| **Certification** | Does the link meet Cat6 / Cat6A? | Cable certifier (insertion loss, NEXT, return loss…) | Acceptance, cable vendor warranty |

**Wiremap – faults a tester reports:**

- **Open** · **Short** – one or more wires not connected or touching.
- **Reversed pair** – the two wires of a pair swapped, e.g. pin 1 ↔ 2.
- **Crossed pair** – a whole pair on the wrong pins, e.g. pair 1-2 ↔ 3-6 (an unintended crossover).
- **Split pair** – every pin is continuous, but the two wires on a pin pair come from **two different twisted pairs**.
  A simple continuity tester **cannot detect it**; the link comes up but crosstalk is high → CRC errors, drop to 100 Mbps.

### 1.7 Common faults

| Symptom | Usual cause | Fix |
|---|---|---|
| NIC links at **100 Mbps** instead of 1 Gbps | Broken / poor contact on pair 4-5 or 7-8 (1 Gbps needs all 4 pairs) | Run a wiremap test, re-terminate both ends, replace the patch cord |
| Intermittent link, rising CRC errors | Split pair, loose crimp, over-length, next to power, CCA cable | Certify / replace the bad segment; check the cable route |
| PoE device keeps rebooting | Not enough PoE budget, CCA / long slim patch cords, wrong PoE class | Check the switch PoE budget, use solid copper cable |
| **Half duplex**, very slow | One end forced to a speed / duplex, the other on auto | Set **auto** on both ends |
| No link light | Broken cable, wrong RJ45 type, port disabled / faulty | Try another patch cord and port, test the cable |

### 1.8 Related in tNetKit

- [This computer › Adapters](page:host-nics) – speed and duplex of each adapter. The diagnosis on [This computer](page:host)
  reports **"The cable runs at 100 Mbps (not 1 Gbps)"**; the Network summary after a scan flags adapters running at 100 Mbps.
- [Monitoring](page:monitor) – continuous ping to catch flapping links; [Device logs](page:logs) receive *link up / down* syslog
  from switches.

### 1.9 Standards

- ANSI/TIA-568.0-D, TIA-568.1-D, TIA-568.2-D (balanced twisted-pair) · TIA-569 (pathways) · TIA-606 (labelling) · TIA-607 (bonding).
- ISO/IEC 11801-1 (generic cabling) · ISO/IEC 14763-2 (installation).
- IEEE 802.3 (Ethernet: 1000BASE-T, 802.3bz 2.5G/5G, 10GBASE-T, 802.3af/at/bt PoE).

## 2. Fibre optics

### 2.1 Pocket card

| Type | Core | Jacket colour (indoor) | 1 Gbps | 10 Gbps | 40 / 100 Gbps |
|---|---|---|---|---|---|
| OM1 | 62.5 µm | Orange | 275 m (SX) | 33 m (SR) | – |
| OM2 | 50 µm | Orange | 550 m (SX) | 82 m (SR) | – |
| OM3 | 50 µm | Aqua | 550 m | 300 m | 100 m / 70 m (SR4) |
| OM4 | 50 µm | Aqua (violet in many places) | 550 m | 400 m | 150 m / 100 m (SR4) |
| OM5 | 50 µm | Lime green | 550 m | 400 m | as OM4, plus SWDM |
| OS2 (single-mode) | 9 µm | Yellow | 5–10 km (LX) | 10 km (LR) · 40 km (ER) | 10 km (LR4) |

- **Single-mode (SMF / OS2)** for distance and future-proofing; **multimode (OM3/OM4)** inside a building / data room.
- **APC (green) must never be mated with UPC (blue).**
- **Inspect & clean before you connect** – contamination is the number one cause of fibre faults.

### 2.2 Terms

- **SMF / MMF** – single-mode fibre (9 µm core, 1310 / 1550 nm lasers) / multimode (50 or 62.5 µm core, 850 nm).
- **Connectors**: **LC** (1.25 mm ferrule – used on SFP transceivers), **SC** (2.5 mm, push-pull – FTTH, older gear),
  **ST** (bayonet – legacy), **MPO/MTP** (12 / 24 fibres in one connector – parallel 40 / 100 / 400 Gbps).
- **Polish**: **UPC** (domed, blue body on SMF) · **APC** (8° angle, **green** body, lower back-reflection – FTTH, CATV).
  Multimode is always UPC (beige / black / aqua body).
- **Transceivers**: SFP (1G) · SFP+ (10G) · SFP28 (25G) · QSFP+ (40G) · QSFP28 (100G). The standard code tells the fibre type:
  **SX / SR** = multimode 850 nm · **LX / LR** = single-mode 1310 nm · **ER / ZR** = single-mode 1550 nm, long reach.
- **BiDi** – one fibre, two wavelengths (e.g. 1310 / 1550 nm): **the two ends must be a matching pair**.
- **dB / dBm** – loss (relative) / optical power (absolute, referenced to 1 mW).
- **DDM / DOM** – the transceiver reports TX / RX power and temperature – read it from the switch CLI.

### 2.3 Types & specs

| Parameter (TIA-568.3-D) | Maximum |
|---|---|
| Multimode fibre attenuation | 3.5 dB/km @ 850 nm · 1.5 dB/km @ 1300 nm |
| Single-mode fibre attenuation | 1.0 dB/km (inside plant) · 0.5 dB/km (outside plant) @ 1310 / 1550 nm |
| One mated connector pair | 0.75 dB |
| One splice | 0.3 dB |
| Return loss | UPC ≥ 50 dB · APC ≥ 60 dB |

**Loss budget** = length (km) × fibre attenuation + connector pairs × 0.75 + splices × 0.3.

Example: 300 m of OM3 at 850 nm with 2 connector pairs (two patch panels): 0.3 × 3.5 + 2 × 0.75 = **2.55 dB** – right at the
2.6 dB limit of 10GBASE-SR over 300 m of OM3 → connectors must be spotless, no extra mated pairs.

### 2.4 Installation / connection

1. **TX at one end goes to RX at the other.** Standard duplex patch cords are already crossed (A–B); no link → swap the two fibres.
2. Both ends must use the **same fibre type** (SMF with SMF, OM3 with OM3/OM4), **matching transceivers** (SR–SR, LR–LR) and the
   **same polish** (UPC–UPC).
3. Bend radius: per the cable vendor (typically ≥ 10 × diameter installed, ≥ 20 × while pulling); bend-insensitive fibre
   (ITU-T G.657) helps but still avoid kinks.
4. Always cap unused connectors and transceiver ports.
5. Short single-mode run with high-power optics (ER / ZR) → **fit an attenuator** so the receiver is not overloaded.

> ⚠ Safety: **never look into a fibre end or transceiver port** – infrared laser light is invisible but can still cause harm.
> Fibre offcuts are very sharp: collect them in a dedicated container.

### 2.5 Testing & pass criteria

| Tool | Used to |
|---|---|
| **Fibre inspection scope** | Check end faces per IEC 61300-3-35 (core zone must be clean) – **inspect before connecting** |
| **Visual fault locator (VFL, 650 nm)** | Find breaks / tight bends in the first few km, check continuity & polarity |
| **Light source + power meter (OLTS)** | Measure end-to-end loss against the loss budget – Tier 1 testing |
| **OTDR** | Locate each splice, connector, bend, break – Tier 2 testing, test in both directions |

- Set the reference with the **one-jumper method** (IEC 61280-4-1 / -2) at the operating wavelengths (850 / 1300 nm multimode,
  1310 / 1550 nm single-mode).
- Pass: measured loss **≤ the budget** from section 2.3; received power (DDM) between the receiver sensitivity and overload in
  the transceiver datasheet.

### 2.6 Common faults

| Symptom | Usual cause | Fix |
|---|---|---|
| No link | TX/RX swapped, mismatched optics (SR with LR), SMF mixed with MMF | Swap the fibre pair; check transceiver codes and fibre type at both ends |
| High loss, flapping link | Dirty connector, tight bend, 50 µm mixed with 62.5 µm | Inspect & clean; find bends with a VFL / OTDR |
| Very high loss from the start | APC mated with UPC | Replace the patch cord with the right polish (check connector body colour) |
| Short link with many errors | Receiver overloaded (long-reach optics on a short run) | Fit an attenuator or use suitable optics |
| Transceiver "not supported" | Switch rejects third-party optics | Use optics certified compatible by the switch vendor |

### 2.7 Related in tNetKit

- [Device logs](page:logs) – receive syslog / SNMP traps from switches: fibre port *link up / down*, optical power (DDM) alarms.
- [Monitoring](page:monitor) – continuous checks of devices behind a fibre link (other buildings, branches).

### 2.8 Standards

- ANSI/TIA-568.3-D (optical fibre cabling) · TIA-598-C (colour coding) · ISO/IEC 11801-1.
- IEC 61300-3-35 (end-face inspection) · IEC 61280-4-1 / -2 (multimode / single-mode attenuation).
- ITU-T G.652.D, G.657 (single-mode fibre) · IEEE 802.3 (1000BASE-SX/LX, 10GBASE-SR/LR/ER, 40/100GBASE-SR4/LR4).

## 3. Special IP ranges

### 3.1 Pocket card

| Range | Used for | Note |
|---|---|---|
| 10.0.0.0/8 · 172.16.0.0/12 · 192.168.0.0/16 | **Private networks** (RFC 1918) | 172.16/12 = 172.16.0.0 – **172.31**.255.255 |
| 100.64.0.0/10 | **CGNAT** – carrier shared space (RFC 6598) | Router WAN in this range → no inbound port forwarding |
| 169.254.0.0/16 | **APIPA** – self-assigned without DHCP (RFC 3927) | A host with this address **got no DHCP lease** |
| 127.0.0.0/8 | Loopback (this host) | |
| 224.0.0.0/4 | Multicast | |
| 192.0.2.0/24 · 198.51.100.0/24 · 203.0.113.0/24 | Documentation examples (TEST-NET, RFC 5737) | Never on real networks |

### 3.2 Terms

- **CIDR /n** – number of network bits (e.g. /24 = 255.255.255.0). The correct term is "/24"; "class C" is pre-1993 wording.
- **Network / broadcast address** – the first / last address of a range, not assigned to hosts (except /31, /32).
- **Wildcard** – the inverse of the mask (ACLs, OSPF): 255.255.255.0 → 0.0.0.255.
- **NAT / CGNAT** – private-to-public translation at the router / at the carrier (double NAT).
- **SLAAC** – IPv6 stateless address autoconfiguration, requires a **/64** subnet.

### 3.3 IPv4 subnet table

| Prefix | Mask | Wildcard | Addresses | Usable hosts |
|---|---|---|---|---|
| /16 | 255.255.0.0 | 0.0.255.255 | 65,536 | 65,534 |
| /20 | 255.255.240.0 | 0.0.15.255 | 4,096 | 4,094 |
| /21 | 255.255.248.0 | 0.0.7.255 | 2,048 | 2,046 |
| /22 | 255.255.252.0 | 0.0.3.255 | 1,024 | 1,022 |
| /23 | 255.255.254.0 | 0.0.1.255 | 512 | 510 |
| /24 | 255.255.255.0 | 0.0.0.255 | 256 | 254 |
| /25 | 255.255.255.128 | 0.0.0.127 | 128 | 126 |
| /26 | 255.255.255.192 | 0.0.0.63 | 64 | 62 |
| /27 | 255.255.255.224 | 0.0.0.31 | 32 | 30 |
| /28 | 255.255.255.240 | 0.0.0.15 | 16 | 14 |
| /29 | 255.255.255.248 | 0.0.0.7 | 8 | 6 |
| /30 | 255.255.255.252 | 0.0.0.3 | 4 | 2 |
| /31 | 255.255.255.254 | 0.0.0.1 | 2 | 2 – point-to-point (RFC 3021) |
| /32 | 255.255.255.255 | 0.0.0.0 | 1 | 1 – single host (loopback, host route) |

### 3.4 Reserved IPv4 ranges (IANA, RFC 6890)

| Range | Meaning |
|---|---|
| 0.0.0.0/8 | "This network" – 0.0.0.0 = any address / no address yet |
| 192.0.0.0/24 | IETF protocol assignments |
| 198.18.0.0/15 | Network device benchmarking (RFC 2544) |
| 240.0.0.0/4 | Reserved, unused |
| 255.255.255.255 | Broadcast on the local subnet |
| 224.0.0.1 · 224.0.0.2 | All hosts · all routers on the subnet |
| 224.0.0.5 · 224.0.0.6 | OSPF |
| 224.0.0.9 · 224.0.0.10 · 224.0.0.18 | RIPv2 · EIGRP · VRRP |
| 224.0.0.251 · 224.0.0.252 | mDNS (.local) · LLMNR |
| 239.0.0.0/8 | Organisation-local multicast (IPTV, cameras) |

### 3.5 IPv6 ranges to know

| Range | Meaning |
|---|---|
| ::1/128 · ::/128 | Loopback · unspecified |
| fe80::/10 | **Link-local** – every IPv6 interface has one, valid on one subnet only |
| fc00::/7 (in practice fd00::/8) | **ULA** – private IPv6 (RFC 4193), generate 40 random bits |
| 2000::/3 | Global unicast |
| 2001:db8::/32 | Documentation |
| ff02::1 · ff02::2 · ff02::fb | All nodes · all routers · mDNS |
| 64:ff9b::/96 | NAT64 |
| ::ffff:0:0/96 | IPv4-mapped addresses |

- Each LAN uses a **/64**; carriers usually delegate a **/56** or **/48** per customer.

### 3.6 Design & practice

1. Pick **uncommon** private ranges: avoid 192.168.0.0/24 and 192.168.1.0/24 (home routers, café Wi-Fi) – a VPN between two
   sites using the same range cannot route. Use 10.x.y.0/24 with x, y by branch / floor / VLAN.
2. Never use someone else's public range internally, never use TEST-NET ranges on real networks.
3. One subnet per VLAN; keep an addressing plan (range, gateway, DHCP scope, reserved static IPs) in the network documentation.
4. Use one gateway convention (e.g. always .1 or .254).

### 3.7 Common faults

| Symptom | Cause | Fix |
|---|---|---|
| Host has a 169.254.x.x address | No DHCP lease (cable, VLAN, DHCP scope full / off) | Check cabling & VLAN, the DHCP scope |
| Port forwarding does not work | Router WAN in 100.64.0.0/10 (CGNAT) or a carrier router in front (double NAT) | Ask for a static / public IP; set the modem to bridge mode |
| VPN is up but remote hosts unreachable | Both sites use the same range | Renumber one side or NAT the VPN |
| Wrong mask (/16 instead of /24) | Static IP typed by hand | Check with the [Subnet calculator](tool:subnet) |

### 3.8 Related in tNetKit

- [Subnet calculator](tool:subnet) – network, broadcast, host range, wildcard.
- [Scan](page:scan) – by default **scans private ranges only** (10/8, 172.16/12, 192.168/16, 100.64/10, 169.254/16, 127/8);
  other ranges must be enabled in Settings › Scope & audit (see [guide section 9](user-guide.md#9)).
- The **Network summary** after a scan detects CGNAT and double NAT; [Network map › Network structure](page:map) tells these situations apart.

### 3.9 Standards

- RFC 1918 (private ranges) · RFC 6598 (CGNAT) · RFC 3927 (IPv4 link-local) · RFC 5737 (TEST-NET) · RFC 3021 (/31) · RFC 6890 (special-purpose).
- RFC 4291 (IPv6 addressing architecture) · RFC 4193 (ULA) · RFC 3849 (2001:db8::/32).
- IANA IPv4 / IPv6 Special-Purpose Address Registry.

## 4. Service ports

### 4.1 Pocket card

| Port | Protocol | Service | Expose to the Internet? |
|---|---|---|---|
| 22 | TCP | SSH / SFTP | Restrict source IPs, use keys |
| 53 | UDP + TCP | DNS | DNS servers only |
| 80 · 443 | TCP (+ UDP 443) | HTTP · HTTPS (UDP 443 = HTTP/3) | Yes (web) |
| 123 | UDP | NTP | No |
| 161 · 162 | UDP | SNMP · SNMP trap | **No** |
| 445 | TCP | SMB (Windows file sharing) | **Never** |
| 3389 | TCP + UDP | RDP (remote desktop) | **No** – use a VPN |
| 500 · 4500 | UDP | IPsec IKE · NAT-T | Yes on a VPN gateway |
| 51820 | UDP | WireGuard | Yes on a VPN gateway |

### 4.2 Terms

- **Port** – a number 0–65535 identifying a service on a host; TCP and UDP have separate port spaces.
- **Port ranges (IANA, RFC 6335)**: 0–1023 *well-known* · 1024–49151 *registered* · 49152–65535 *dynamic / ephemeral*
  (client-side temporary ports – Windows 49152–65535, Linux default 32768–60999).
- **TCP** – connection-oriented, scanned by opening a connection; **UDP** – connectionless, no reply does not mean closed.
- **Open · closed · filtered** – a service answers · the host refuses · a firewall drops the packet, no answer.

### 4.3 Common ports

| Port | Protocol | Service | Note |
|---|---|---|---|
| 20 · 21 | TCP | FTP | Unencrypted – replace with SFTP / FTPS |
| 23 | TCP | Telnet | Unencrypted – disable, use SSH |
| 25 · 465 · 587 | TCP | SMTP · SMTPS · mail submission | |
| 67 · 68 | UDP | DHCP server · client | |
| 69 | UDP | TFTP | Firmware / config loading, no password |
| 88 | TCP + UDP | Kerberos | Active Directory |
| 110 · 995 | TCP | POP3 · POP3S | |
| 135 | TCP | Microsoft RPC | |
| 137 · 138 · 139 | UDP · UDP · TCP | NetBIOS name · datagram · session | |
| 143 · 993 | TCP | IMAP · IMAPS | |
| 389 · 636 | TCP | LDAP · LDAPS | 3268 / 3269 Global Catalog |
| 514 · 6514 | UDP · TCP | Syslog · Syslog over TLS | |
| 554 | TCP | RTSP | IP camera streams |
| 631 · 9100 | TCP | IPP · raw printing | Printers |
| 853 | TCP | DNS over TLS (DoT) | |
| 1194 | UDP | OpenVPN | |
| 1433 · 3306 · 5432 | TCP | SQL Server · MySQL · PostgreSQL | **Never** expose to the Internet |
| 1812 · 1813 | UDP | RADIUS authentication · accounting | Enterprise Wi-Fi (802.1X) |
| 1900 · 5353 | UDP | SSDP (UPnP) · mDNS | Device discovery |
| 3478 | UDP | STUN / TURN | Video calls |
| 5060 · 5061 | UDP / TCP | SIP · SIP TLS | IP telephony |
| 5900 | TCP | VNC | **Never** expose to the Internet |
| 5985 · 5986 | TCP | WinRM HTTP · HTTPS | Windows remote management |
| 6379 · 27017 | TCP | Redis · MongoDB | **Never** expose to the Internet |
| 8291 · 8728 | TCP | MikroTik Winbox · API | Management network only |
| 49 | TCP | TACACS+ | Network device admin authentication |

### 4.4 Good practice

1. **Deny by default**, open only what is needed; record the reason, owner and review date for every open port.
2. Management services (SSH, RDP, Winbox, web admin, SNMP) only from the **management network / VPN**, never from the Internet.
3. Disable legacy cleartext protocols: Telnet, FTP, SNMP v1/v2c (use SNMPv3), HTTP admin (use HTTPS).
4. Re-check from **outside** after every NAT / firewall change (what is really open, not what the config says).

### 4.5 Testing & common faults

| Symptom | Cause | Fix |
|---|---|---|
| Port shows "filtered" | Host firewall / firewall on the path | Check Windows Firewall, ACLs, NAT |
| Service running but port "closed" | Service listens on 127.0.0.1 only or on another port | Check the service's listen settings |
| TCP scan does not show DNS / SNMP / NTP | These run over **UDP** | Use dedicated tools: [DNS lookup](tool:dns), [Device identification](tool:discover) (SNMP) |
| Port open to the Internet unexpectedly | UPnP on the router opened it | Disable UPnP or review the list in the Network summary |

### 4.6 Related in tNetKit

- [Port scan](tool:ports) – TCP scan of one host with banners; a 64-service table with risk levels (normal · remote admin · legacy cleartext).
- [Security](page:security) – read-only security check: risky open ports, SMB, Telnet, FTP…
- **Network summary** – router ports opened to the Internet via UPnP.
- tNetKit only uses **TCP connect** scans (no admin rights, no stealth scans); UDP services are identified with dedicated probes
  (DNS, SNMP, mDNS, SSDP, NetBIOS).

### 4.7 Standards

- IANA Service Name and Transport Protocol Port Number Registry · RFC 6335 (port management).
- CIS Controls v8 (control 4 – secure configuration, control 12 – network infrastructure) – only run necessary services.
