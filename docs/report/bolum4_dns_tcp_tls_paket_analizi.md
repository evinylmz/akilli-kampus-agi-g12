# Rapor Bölüm 4 — DNS, ARP, TCP ve TLS Paket Açıklamaları

## 4.1 Docker Yerleşik Servis Keşfi ve DNS Çözümlemesi

`users` ağında (`10.77.10.0/24`) çalışan istemcilerin ters vekile sabit IP ezberlemeden erişebilmesi için `compose.yaml` içinde `proxy` servisine `portal.g12.test` ağ takma adı (`aliases`) atanmıştır. `client1` konteyneri içinden `dig portal.g12.test` komutu çalıştırıldığında (`evidence/task3_dns_and_pcap_summary.txt`):

- Sorgunun konteynerin `/etc/resolv.conf` dosyasında tanımlı `127.0.0.11#53` adresine iletildiği,
- `status: NOERROR` yanıtıyla `portal.g12.test. 600 IN A 10.77.10.10` kaydının döndüğü,
- Döndürülen `10.77.10.10` adresinin `docker inspect g12-proxy` çıktısındaki gerçek `g12_users` konteyner IP'si ile birebir örtüştüğü doğrulanmıştır.

### Neden DHCP veya Bağımsız Yetkili DNS Sunucusu Değildir?

Docker'ın kullanıcı tanımlı köprü ağlarındaki bu isim çözümleme mekanizması geleneksel kurumsal ağlardaki DHCP + yetkili DNS yapısından iki temel noktada ayrılır:

1. **DHCP Kullanılmaz:** Konteynerler açılışta ağa yayın (broadcast) yaparak `DHCP DISCOVER/OFFER/REQUEST/ACK` (UDP 67/68) paketleriyle dinamik IP kiralamaz. Docker `libnetwork` IPAM bileşeni, konteyner başlatılmadan önce sanal Ethernet (`veth`) arayüzüne `10.77.10.10` / `10.77.10.11` adreslerini Linux çekirdeği `netlink` arayüzü üzerinden doğrudan atar.
2. **Bağımsız Yetkili (Authoritative) DNS Sunucusu Yoktur:** Alt ağda çalışan ayrı bir DNS sunucu konteyneri veya `SOA`/`NS` kayıtlarına sahip yetkili bir alan adı bölgesi bulunmaz. `dig` yanıt başlığındaki bayraklar `flags: qr rd ra` olup **`aa` (Authoritative Answer) biti yer almaz** ve `AUTHORITY: 0` döner. `127.0.0.11` adresi konteynerin kendi `lo` (loopback) ad alanındadır; Linux `netfilter` (`DOCKER_OUTPUT` DNAT kuralı) `127.0.0.11:53` hedefini Docker Engine (`dockerd`) sürecinin gömülü DNS dinleyicisine yönlendirir. Bu çözümleyici yalnızca **aynı Docker ağını paylaşan** konteyner adlarını ve alias kayıtlarını çözer.

## 4.2 PCAP 1: DNS Sorgu ve Yanıt Paketleri (`task3_dns_query.pcap`)

DNS trafiği konteyner ad alanındaki `127.0.0.11` geri dönüş adresini kullandığından `eth0` arayüzüne çıkmaz. Bu nedenle yakalama işlemi `client1` içinde `tcpdump -i any "host 127.0.0.11"` ile gerçekleştirilmiş ve `netfilter` DNAT davranışı paket düzeyinde gözlemlenmiştir:

- **Paket #1 (`127.0.0.1:36104 -> 127.0.0.11:59607`, UDP, `56 B`):** `dig` aracının `127.0.0.11:53` hedefine gönderdiği `portal.g12.test IN A?` sorgusudur. Paket `lo` arayüzünde yakalandığında `DOCKER_OUTPUT` DNAT zinciri hedef portu Docker gömülü çözümleyicisinin dinamik dinleme portuna (`59607`) çevirmiş durumdadır.
- **Paket #2 (`127.0.0.11:53 -> 127.0.0.1:36104`, UDP, `64 B`):** Docker gömülü DNS çözümleyicisinin döndürdüğü `1/0/0 A 10.77.10.10` yanıtıdır (`conntrack` ters dönüşümüyle kaynak port tekrar `53` olarak görülür).

## 4.3 PCAP 2: ARP, TCP Üçlü El Sıkışma ve TLS 1.3 Oturumu (`task3_arp_tcp_tls.pcap`)

Aynı `users` ağında katmanlar arası etkileşimi eksiksiz yakalamak için önce `client1` üzerindeki komşu önbelleği temizlenmiş (`ip neigh flush 10.77.10.10`), ardından `eth0` arayüzü dinlenirken `curl --http1.1 --cacert /etc/kampus-certs/caddy-ca.crt https://portal.g12.test/health` isteği çalıştırılmıştır. Yakalanan 17 paketin aşama bazlı analizi aşağıdadır:

1. **Veri Bağı Katmanı — ARP Çözümlemesi (Paket #1 – #2):**
   - **Paket #1:** `client1` (`10.77.10.11`), hedef `10.77.10.10` kendi `/24` alt ağında olduğundan L2 yayın çerçevesiyle `ARP Request: who-has 10.77.10.10 tell 10.77.10.11` gönderir.
   - **Paket #2:** `proxy` (`10.77.10.10`), tekil (unicast) `ARP Reply: 10.77.10.10 is-at 96:55:6c:df:b8:5c` yanıtıyla MAC adresini bildirir (`~89 µs`).

2. **Taşıma Katmanı — TCP Üçlü El Sıkışma (Paket #3 – #5):**
   - **Paket #3 (`[SYN]`):** `10.77.10.11:45070 -> 10.77.10.10:443`, `seq=689241649`, `win=64240`, `MSS=1460`.
   - **Paket #4 (`[SYN, ACK]`):** `10.77.10.10:443 -> 10.77.10.11:45070`, `seq=3069753284`, `ack=689241650` (`seq_client + 1`).
   - **Paket #5 (`[ACK]`):** `10.77.10.11:45070 -> 10.77.10.10:443`, göreli `ack=1`; bağlantı `ESTABLISHED` durumuna geçer.

3. **Güvenlik Katmanı — TLS 1.3 El Sıkışması (Paket #6 – #10):**
   - **Paket #6 (`TLS Handshake: ClientHello`, `517 B`):** İstemci desteklediği TLS 1.3 şifre kümelerini, Diffie-Hellman anahtar payını (`key_share`), ALPN (`http/1.1`) bilgisini ve `SNI=portal.g12.test` sunucu adı uzantısını gönderir.
   - **Paket #8 (`TLS Handshake: ServerHello` + Şifreli Kayıtlar, `1435 B`):** Caddy `ServerHello` ile oturum anahtarını seçer; ardından TLS 1.3 protokolü gereği `EncryptedExtensions`, yerel CA imzalı sunucu sertifikası (`Certificate`), `CertificateVerify` ve sunucu `Finished` mesajlarını şifreli kayıtlar (`TLS Record Type 23`) içinde iletir. (Paket #7 ve #9 karşılıklı TCP `ACK` onaylarıdır.)
   - **Paket #10 (`ChangeCipherSpec` + İstemci `Finished`, `64 B`):** `curl`, sunucu sertifikasını `--cacert caddy-ca.crt` ile doğruladıktan sonra el sıkışmayı tamamlar (`curl -k` kullanılmamıştır).

4. **Uygulama Verisi ve Oturum Sonlandırma (Paket #11 – #17):**
   - **Paket #11 (`107 B`) ve Paket #13 (`302 B`):** Şifreli `TLS ApplicationData` kayıtları içinde sırasıyla `GET /health HTTP/1.1` isteği ve `HTTP/1.1 200 OK` JSON yanıtı taşınır (Paket #12 TCP `ACK`).
   - **Paket #14 (`24 B`) ve Paket #16 (`24 B`):** Şifreli TLS `close_notify` oturum kapatma uyarılarıdır; **Paket #15 (`[FIN, ACK]`)** ve **Paket #17 (`[RST]`)** ile TCP bağlantısı sonlandırılır.
