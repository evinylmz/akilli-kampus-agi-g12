# DNS, ARP, TCP ve TLS Protokol İncelemesi (Görev 3 / Rapor Bölüm 4)

Bu belge, `evidence/task3_dns_query.pcap`, `evidence/task3_arp_tcp_tls.pcap` ve `evidence/task3_dns_and_pcap_summary.txt` kanıt dosyalarındaki gerçek paket yakalamalarının numaralandırılmış teknik analizini içerir.

## 1. Docker Yerleşik DNS Çözümlemesi ve Gerçek IP Karşılaştırması

`client1` konteynerinin `/etc/resolv.conf` dosyasında ad sunucusu olarak `nameserver 127.0.0.11` tanımlıdır. `users` (`10.77.10.0/24`) ağında `proxy` servisine tanımlanan `portal.g12.test` takma adı `dig` ile çözümlendiğinde:

- **`dig portal.g12.test` yanıtı:** `portal.g12.test. 600 IN A 10.77.10.10` (`SERVER: 127.0.0.11#53`, `status: NOERROR`)
- **`docker inspect g12-proxy` gerçek adresi (`g12_users`):** `10.77.10.10`

İki adres birebir eşleşmektedir.

### Neden DHCP veya Bağımsız Yetkili DNS Sunucusu Değildir?

1. **DHCP Değildir:** Konteyner IP adresleri (`10.77.10.10`, `10.77.10.11` vb.) konteyner içinden yayınlanan `DHCP DISCOVER / OFFER / REQUEST / ACK` (UDP 67/68) mesajlarıyla dinamik kiralama yoluyla alınmaz. Docker Engine (`libnetwork` IPAM sürücüsü), konteyner başlatılırken sanal Ethernet (`veth`) çiftini oluşturur ve IP adresini doğrudan ağ ad alanına (network namespace) çekirdek `netlink` çağrısıyla statik olarak atar.
2. **Bağımsız Yetkili (Authoritative) DNS Sunucusu Değildir:** Ağ üzerinde ayrı bir BIND/CoreDNS konteyneri veya `SOA` / `NS` kayıtlarına sahip yetkili bir alan adı bölgesi (zone) yoktur. `dig` çıktısındaki bayraklar `flags: qr rd ra` olup **`aa` (Authoritative Answer) bayrağı kapalıdır** ve `AUTHORITY: 0` döner. Sorgular konteynerin kendi `lo` (loopback) arayüzündeki `127.0.0.11:53` adresine gider; Linux `netfilter` (`DOCKER_OUTPUT` DNAT zinciri) bu paketi Docker daemon'ın (`dockerd`) gömülü isim çözümleyicisine yönlendirir. Gömülü çözümleyici yalnızca **aynı kullanıcı tanımlı Docker ağını paylaşan** servis/alias adlarını (`portal.g12.test`) çözer; dış sorguları ana makinenin üst DNS sunucusuna iletir.

## 2. PCAP 1 Analizi — `evidence/task3_dns_query.pcap`

DNS trafiği `127.0.0.11` üzerinden aktığı için `eth0` yerine istemcinin ağ ad alanında `-i any` (`lo` loopback dahil) arayüzü dinlenerek yakalanmıştır:

| Paket No | Arayüz | Kaynak → Hedef | Protokol | Açıklama |
| :--- | :--- | :--- | :--- | :--- |
| **#1** | `lo` | `127.0.0.1:36104` → `127.0.0.11:59607` | UDP / DNS | `dig` tarafından `127.0.0.11:53` hedefine gönderilen `portal.g12.test IN A?` sorgusu (`DOCKER_OUTPUT` DNAT kuralı sonrası Docker gömülü DNS dinleme portuna yönlendirilmiş hali, `56 B`). |
| **#2** | `lo` | `127.0.0.11:53` → `127.0.0.1:36104` | UDP / DNS | Docker gömülü DNS yanıtı: `1/0/0 A 10.77.10.10` (`64 B`, conntrack ters dönüşümü ile kaynak port `53`). |

## 3. PCAP 2 Analizi — `evidence/task3_arp_tcp_tls.pcap`

`client1` (`10.77.10.11`) üzerinde komşu önbelleği (`ip neigh flush 10.77.10.10`) temizlendikten sonra `eth0` arayüzünde `curl --http1.1 --cacert /etc/kampus-certs/caddy-ca.crt https://portal.g12.test/health` komutu çalıştırılmış ve tek oturumda L2 ARP, L4 TCP ve L6/L7 TLS 1.3 aşamalarının tamamı (17 paket) yakalanmıştır:

| Paket No | Katman / Tür | Kaynak → Hedef | Bayrak / Boyut | Teknik Açıklama |
| :--- | :--- | :--- | :--- | :--- |
| **#1** | L2 ARP Request | `10.77.10.11` → Broadcast | `28 B` | `Who has 10.77.10.10? Tell 10.77.10.11` — İstemci, DNS'ten öğrendiği `10.77.10.10` IP'sinin MAC adresini `users` köprüsünde sorar. |
| **#2** | L2 ARP Reply | `10.77.10.10` → `10.77.10.11` | `28 B` | `10.77.10.10 is at 96:55:6c:df:b8:5c` — `proxy` konteyneri kendi MAC adresini bildirir. |
| **#3** | L4 TCP (1/3) | `10.77.10.11:45070` → `10.77.10.10:443` | `[SYN]`, `0 B` | **TCP üçlü el sıkışma 1. adım:** İstemci başlangıç sıra numarası (`seq=689241649`, `MSS=1460`) ile bağlantı başlatır. |
| **#4** | L4 TCP (2/3) | `10.77.10.10:443` → `10.77.10.11:45070` | `[SYN, ACK]`, `0 B` | **TCP üçlü el sıkışma 2. adım:** `proxy` kendi `seq=3069753284` değerini ve `ack=689241650` onayını gönderir. |
| **#5** | L4 TCP (3/3) | `10.77.10.11:45070` → `10.77.10.10:443` | `[ACK]`, `0 B` | **TCP üçlü el sıkışma 3. adım:** İstemci `ack=1` (göreli) gönderir; TCP bağlantısı `ESTABLISHED` durumuna geçer. |
| **#6** | TLS Handshake | `10.77.10.11:45070` → `10.77.10.10:443` | `[PSH, ACK]`, `517 B` | **TLS 1.3 `ClientHello`:** Desteklenen şifre takımları, anahtar paylaşımı (`key_share`), ALPN (`http/1.1`) ve `SNI=portal.g12.test` uzantısını taşır. |
| **#7** | L4 TCP | `10.77.10.10:443` → `10.77.10.11:45070` | `[ACK]`, `0 B` | `proxy` tarafından `ClientHello` segmentinin TCP onayı (`ack=518`). |
| **#8** | TLS Handshake | `10.77.10.10:443` → `10.77.10.11:45070` | `[PSH, ACK]`, `1435 B` | **TLS 1.3 `ServerHello`** + uyumluluk amaçlı `ChangeCipherSpec` + şifreli TLS 1.3 el sıkışma kayıtları (`EncryptedExtensions`, Caddy yerel CA imzalı sunucu `Certificate`, `CertificateVerify`, `Finished`). |
| **#9** | L4 TCP | `10.77.10.11:45070` → `10.77.10.10:443` | `[ACK]`, `0 B` | İstemcinin sunucu TLS el sıkışma paketini TCP düzeyinde onaylaması (`ack=1436`). |
| **#10** | TLS Handshake | `10.77.10.11:45070` → `10.77.10.10:443` | `[PSH, ACK]`, `64 B` | İstemci sunucu sertifikasını `caddy-ca.crt` ile doğruladıktan sonra `ChangeCipherSpec` + şifreli istemci `Finished` mesajını gönderir; **TLS 1.3 el sıkışması tamamlanır**. |
| **#11** | TLS App Data | `10.77.10.11:45070` → `10.77.10.10:443` | `[PSH, ACK]`, `107 B` | Şifreli `GET /health HTTP/1.1` uygulama isteği (`TLS Record Type 23`). |
| **#12** | L4 TCP | `10.77.10.10:443` → `10.77.10.11:45070` | `[ACK]`, `0 B` | İstek verisinin TCP onayı (`ack=689`). |
| **#13** | TLS App Data | `10.77.10.10:443` → `10.77.10.11:45070` | `[PSH, ACK]`, `302 B` | Şifreli `HTTP/1.1 200 OK` ve JSON sağlık yanıtı (`TLS Record Type 23`). |
| **#14–#17** | TLS / TCP Kapanış | Çift yönlü | `close_notify` + `FIN`/`RST` | Paket #14 ve #16 şifreli TLS `close_notify` (`24 B`) uyarılarını, Paket #15 `[FIN, ACK]` ve Paket #17 `[RST]` ise TCP oturumunun kapatılmasını gösterir. |
