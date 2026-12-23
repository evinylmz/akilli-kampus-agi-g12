# Rapor Bölüm 2 — Topoloji, IP Planı ve Erişim Matrisi

## 2.1 Ağ Mimarisi Tasarımı ve Alt Ağ Seçimi

Akıllı Kampüs Ağı laboratuvar ortamı, aynı fiziksel/sanal Linux makinesi üzerinde çalışmasına karşın kullanıcı erişim katmanını, IoT saha cihazlarını ve arka uç uygulama servislerini ağ katmanında (L2/L3) birbirinden ayırmak amacıyla **üç bağımsız Docker `bridge` ağı** üzerine kurulmuştur:

1. **`users` (`g12_users` — `10.77.10.0/24`):** Kampüs kullanıcı istemcilerini (`client1`, `client2`) ve dış HTTPS ters vekil arayüzünü (`proxy`) barındırır.
2. **`devices` (`g12_devices` — `10.77.20.0/24`):** Saha IoT sensör düğümlerini (`sensor1`, `sensor2`) ve MQTT mesaj aracısının (`broker`) cihaz tarafı arayüzünü barındırır.
3. **`backend` (`g12_backend` — `10.77.30.0/24`, `internal: true`):** Web uygulama örneklerini (`app1`, `app2`), MQTT veri toplayıcısını (`collector`) ve `proxy` ile `broker` servislerinin iç ağ arayüzlerini barındırır.

Kurulum öncesinde ana makine (`Ubuntu 24.04.5 LTS / WSL2`) yönlendirme tablosu `ip route` ile incelenmiş; ana arayüzün `192.168.208.0/20`, varsayılan `docker0` köprüsünün ise `172.17.0.0/16` bloğunu kullandığı doğrulanmıştır. `10.77.0.0/16` adres uzayı yerel ağ, kampüs ağı veya VPN rotalarıyla çakışmadığından şartnamede önerilen adres planı birebir benimsenmiştir. Tüm servislerin bağlı olduğu ağlar `compose.yaml` içinde açıkça belirtilmiş; Docker Compose'un tüm konteynerleri ortak bir varsayılan (`default`) ağda birleştirmesi engellenmiştir.

## 2.2 Çok Ağa Bağlı Servisler ve Yönlendirme Yasağı

Mimari tasarım gereği `proxy` (`users` + `backend`) ve `broker` (`devices` + `backend`) ikişer ağ arayüzüne (`eth0`, `eth1`) sahiptir. Bu bileşenlerin birer IP yönlendiricisi (L3 router) gibi davranarak alt ağlar arasındaki yalıtımı delmesini önlemek için üç katmanlı koruma uygulanmıştır:

- **Çekirdek düzeyinde yönlendirme kapatma:** Her iki konteynerde `sysctls` aracılığıyla `net.ipv4.ip_forward=0` zorlanmıştır (`evidence/task2_ip_addr_route.txt` ve `evidence/task2_isolation_tests.txt` içinde doğrulanmıştır).
- **Köprüler arası `iptables` yalıtımı:** Docker Engine'in ana makine `FORWARD` zincirine eklediği `DOCKER-ISOLATION-STAGE-1` ve `DOCKER-ISOLATION-STAGE-2` kuralları, `g12_users`, `g12_devices` ve `g12_backend` sanal köprüleri arasında doğrudan L3 paket geçişini düşürmektedir (`DROP`).
- **`internal: true` arka uç kısıtlaması:** `g12_backend` ağı `internal: true` olarak tanımlandığından, yalnızca bu ağa bağlı olan `app1`, `app2` ve `collector` konteynerlerinin yönlendirme tablosuna varsayılan ağ geçidi (`default via 10.77.30.1`) atanmamaktadır. Bu konteynerler yalnızca `10.77.30.0/24` yerel bağlantısını (`scope link`) bilir; dış internete veya diğer alt ağlara paket çıkaramaz (`OSError: [Errno 101] Network is unreachable`).

## 2.3 Konteyner IP, Ağ Geçidi ve Yetki Tablosu

| Bileşen | `users` (`10.77.10.0/24`) | `devices` (`10.77.20.0/24`) | `backend` (`10.77.30.0/24`) | Varsayılan Rota (`default`) | Ana Makine Portu | Ek Yetki (`CapAdd`) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Ağ Geçidi** | `10.77.10.1` | `10.77.20.1` | `10.77.30.1` *(iç)* | — | — | — |
| `client1` | `10.77.10.11` | — | — | `via 10.77.10.1` | Yok | `NET_ADMIN` |
| `client2` | `10.77.10.12` | — | — | `via 10.77.10.1` | Yok | Yok |
| `proxy` | `10.77.10.10` (`portal.g12.test`) | — | `10.77.30.10` | `via 10.77.10.1` (`ip_forward=0`) | `127.0.0.1:8443->443/tcp` | Yok |
| `app1` | — | — | `10.77.30.11` | **Yok** (`internal: true`) | Yok | Yok |
| `app2` | — | — | `10.77.30.12` | **Yok** (`internal: true`) | Yok | Yok |
| `broker` | — | `10.77.20.10` | `10.77.30.20` | `via 10.77.20.1` (`ip_forward=0`) | Yok | Yok |
| `sensor1` | — | `10.77.20.11` | — | `via 10.77.20.1` | Yok | `NET_ADMIN` |
| `sensor2` | — | `10.77.20.12` | — | `via 10.77.20.1` | Yok | `NET_ADMIN` |
| `collector` | — | — | `10.77.30.30` | **Yok** (`internal: true`) | Yok | Yok |

En az yetki (least privilege) ilkesi uyarınca `NET_ADMIN` yetkisi yalnızca kontrollü ağ bozulması (`tc netem`) deneylerinde çıkış arayüzüne kural ekleyecek olan `client1`, `sensor1` ve `sensor2` konteynerlerine verilmiş; `proxy`, `broker`, `app1`, `app2`, `collector` ve `client2` standart yetkilerle sınırlandırılmıştır (`evidence/task2_security_audit.txt`).

## 2.4 Erişim Matrisi ve Doğrudan Erişim Yasağı Testleri

Ağ katmanı yalıtımı (L3) ile uygulama katmanı konu yetkilendirmesi (MQTT ACL) birbirinden bağımsız katmanlar olarak tasarlanmış ve ayrı ayrı doğrulanmıştır:

| Kaynak → Hedef | Katman | Beklenen Kural | Test Koşulu ve Gözlenen Kanıt |
| :--- | :--- | :--- | :--- |
| `client1` → `proxy` (`portal.g12.test:443`) | Ağ + TLS | İzinli | `--cacert caddy-ca.crt` ile `HTTP 200 OK` (`curl -k` kullanılmadan doğrulandı). |
| `client1` → `app1` (`10.77.30.11:8000`) | Ağ (L3) | **Engelli** | `collector` üzerinden `app1` ve `app2`'nin `HTTP 200` döndürdüğü kanıtlandıktan hemen sonra `client1` bağlantısı `3001 ms` sonunda zaman aşımıyla (`curl exit 28`) reddedildi. |
| `sensor1` → `app1` (`10.77.30.11:8000`) | Ağ (L3) | **Engelli** | `app1` ayaktayken `sensor1` üzerinden başlatılan doğrudan TCP soket bağlantısı (`10.77.30.11:8000`) `TimeoutError` ile başarısız oldu. |
| `sensor1/2` → `broker` (`10.77.20.10:8883`) | Ağ + TLS + Kimlik | İzinli | Yalnızca kendi kimliği ve kendi sensör konusuna (`campus/g12/sensorX/...`) MQTT 5.0 + TLS yayını yapabilir. |
| `sensor1` → `sensor2` konusu | Uygulama (ACL) | **Engelli** | Ağ erişimi olsa dahi Mosquitto konu tabanlı ACL katmanında yayın engellenir. |
| `collector` → `broker` (`10.77.30.20:8883`) | Uygulama (ACL) | Salt okunur | `campus/g12/+/...` konularını okur; yayın (publish) denemesi ACL tarafından reddedilir. |
