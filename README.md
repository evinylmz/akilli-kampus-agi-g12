# Akıllı Kampüs Ağı — Grup 12 (`akilli-kampus-agi-g12`)

Bilgisayar Ağları dersi dönem projesi kapsamında; kampüs web portalı hizmetini ve IoT sensör haberleşmesini tek bir Linux makinesi üzerinde **birbirinden ayrılmış üç sanal ağ** (`users`, `devices`, `backend`) ile çalıştıran, yetkisiz erişimleri ağ ve uygulama katmanlarında engelleyen, kontrollü ağ bozulması (`tc netem`) ve sunucu kesintisi (failover) altında davranışı ölçülebilir biçimde doğrulayan Docker Compose laboratuvar ortamı.

---

## 1. Gereksinimler

- **İşletim Sistemi:** Linux makinesi veya Linux sanal makinesi / WSL2 (`Ubuntu 24.04 LTS` önerilir; Windows ve macOS kullanıcıları Linux ağ araçlarının (`ip`, `tc netem`, `tcpdump`) birebir çalışması için Linux VM / WSL2 içinde çalıştırmalıdır).
- **Kaynak Hedefi:** 4 sanal CPU, 6 GB RAM, 20 GB boş disk alanı.
- **Yazılımlar:**
  - Docker Engine (`28.x` / `29.x`+)
  - Docker Compose eklentisi (`v2.x` / `v5.x`+)
  - Linux `iproute2` (`ip`, `tc`) ve çekirdek `sch_netem` modülü
- **İnternet Gereksinimi:** **İlk çalıştırmada** sabit sürüm ve `sha256` digest ile tanımlanmış konteyner imajlarının (`python:3.12.8-slim-bookworm`, `caddy:2.8.4-alpine`, `eclipse-mosquitto:2.0.20`) ve istemci imajı paketlerinin indirilmesi için **internet bağlantısı gerekir**. İmajlar yerel önbelleğe alındıktan sonra tüm deneyler çevrimdışı çalışır.

---

## 2. Mimari ve Ağ Yalıtımı Özeti

Ayrıntılı topoloji diyagramı, IP tablosu ve erişim matrisi için: [`docs/topology.md`](docs/topology.md)

```mermaid
flowchart LR
    subgraph USERS["users (10.77.10.0/24)"]
        C1["client1 (10.77.10.11)"]
        C2["client2 (10.77.10.12)"]
        PU["proxy (10.77.10.10 / portal.g12.test)"]
    end

    subgraph DEVICES["devices (10.77.20.0/24)"]
        S1["sensor1 (10.77.20.11)"]
        S2["sensor2 (10.77.20.12)"]
        BD["broker (10.77.20.10)"]
    end

    subgraph BACKEND["backend (10.77.30.0/24, internal: true)"]
        PB["proxy (10.77.30.10)"]
        A1["app1 (10.77.30.11:8000)"]
        A2["app2 (10.77.30.12:8000)"]
        BB["broker (10.77.30.20)"]
        COL["collector (10.77.30.30)"]
    end

    C1 -- "HTTPS 443" --> PU
    C2 -- "HTTPS 443" --> PU
    PU === PB
    PB -- "HTTP 8000" --> A1
    PB -- "HTTP 8000" --> A2

    S1 -- "MQTT TLS 8883" --> BD
    S2 -- "MQTT TLS 8883" --> BD
    BD === BB
    COL -- "MQTT TLS 8883" --> BB
```

### Güvenlik ve Yalıtım İlkeleri
- **Ayrık Ağlar:** Ortak varsayılan (`default`) ağ kullanılmaz. `backend` ağı `internal: true` olarak yapılandırılmıştır; yalnızca `backend` ağına bağlı servislerin (`app1`, `app2`, `collector`) dış ağ geçidi (`default` rotası) yoktur.
- **Yönlendirici Yasağı:** İki ağa bağlı olan `proxy` ve `broker` konteynerlerinde `net.ipv4.ip_forward=0` zorlanmıştır; ağlar arası IP yönlendirmesi yapamazlar.
- **Şifreleme Sınırı:** `users` ağındaki istemciler ile `proxy` arasındaki dış bağlantı **TLS 1.3 (HTTPS 443)** ile korunur; `proxy` üzerinde TLS sonlandırma yapılır ve yalıtılmış `backend` (`internal: true`) ağı içindeki `proxy -> app1/app2:8000` trafiği şifrelenmemiş **HTTP** üzerinden taşınır.
- **Port ve Anahtar Güvenliği:** `app1`, `app2` ve `broker` ana makineye port açmaz. Yalnızca `proxy`, isteğe bağlı yerel tarayıcı kontrolü için `127.0.0.1:8443->443` olarak bağlanmıştır. Caddy yerel CA özel anahtarı (`root.key`) yalnızca `proxy` volume'u içinde kalır; istemcilere yalnızca açık CA sertifikası (`config/certs/caddy-ca.crt`, salt okunur) verilir.

---

## 3. Kurulum, Çalıştırma, Durdurma ve Temizleme

### Tek Komutla Kurulum ve Başlatma
Temiz bir klondan tüm ortamı ayağa kaldırmak için proje kök dizininde tek komut yeterlidir:

```bash
./scripts/up.sh
```

`up.sh` betiği sırasıyla:
1. Yerelde `.env` yoksa `.env.example` şablonundan kopyalar ve örnek parola alanlarını rastgele yerel parolalarla doldurur (`.env` ve `*.crt` dosyaları `.gitignore` ile depo dışında tutulur).
2. `docker compose config --quiet` ile yapılandırmayı doğrular.
3. `scripts/mqtt_setup.sh` ile MQTT TLS sertifikasını ve kullanıcılarını oluşturur (ayrıntı: [`docs/mqtt.md`](docs/mqtt.md)).
4. `docker compose up -d --build` ile 9 servisin tamamını başlatır.
5. Caddy'nin yerel CA **açık** sertifikasını `config/certs/caddy-ca.crt` konumuna çıkarır (`root.key` dışarı kopyalanmaz).

*(Alternatif doğrudan Compose komutu: `cp -n .env.example .env`, `.env` içindeki `CHANGE_ME` parolalarını değiştirin, ardından `./scripts/mqtt_setup.sh && docker compose up -d --build`)*

### Doğrulama ve Kanıt Betikleri (Görev 1, 2, 3, 5)

```bash
# Görev 1: Sürüm listesi, Compose doğrulaması ve çalışan servis kanıtlarını üret
./scripts/collect_task1_evidence.sh

# Görev 2: Konteyner IP/rota tablolarını çıkar ve pozitif/negatif ağ yalıtımı testlerini çalıştır
./scripts/test_isolation.sh

# Görev 3: Docker gömülü DNS çözümlemesini doğrula ve DNS + ARP/TCP/TLS PCAP kayıtlarını yakala
./scripts/capture_task3_protocols.sh

# Güvenlik ve en az yetki (NET_ADMIN, port ifşası, CA özel anahtar) denetimini çalıştır
./scripts/audit_security.sh

# Görev 5: Broker TLS, kimlik doğrulama ve ACL testlerini çalıştır
./scripts/test_mqtt_security.sh

# Görev 5: İki sensörden en az 60 sn veri topla (evidence/task5_mqtt_data.csv)
./scripts/mqtt_run.sh

# Teslim paketini (BA_2026_2027_grup12.zip) gizli veri sızıntı kontrolüyle üret
./scripts/build_submission_zip.sh
```

### Ağ Bozulması, Ölçüm ve Grafikler (Görev 6, 7)

```bash
# Kısa denemeler: results/trial/ altına yazar, git'e ve rapora girmez
./scripts/bench/run_http.sh --trial
./scripts/bench/run_mqtt.sh --trial

# Gerçek ölçümler: önce docs/hipotezler.md commit edilmiş olmalıdır. Aynı anda çalıştırmayın.
./scripts/bench/run_http.sh   # 900 istek
./scripts/bench/run_mqtt.sh   # 18 koşu, yaklaşık 45 dakika; bilgisayar uyku moduna geçmemeli

# Tek bir profili elle uygula / temizle
./scripts/netem/netem.sh apply P1 client1
./scripts/netem/netem.sh clear client1

# Hesap testlerini çalıştır, results/summary/ tablolarını ve results/figures/ grafiklerini üret
./scripts/analyze.sh
```

### Durdurma ve Temizleme

```bash
# Servisleri ve sanal ağları durdur
./scripts/down.sh

# Tam temizlik (konteynerler, ağlar, volume'lar ve yerel üretilen açık sertifikaları sıfırla)
./scripts/down.sh --clean
```

---

## 4. Klasör Yapısı

| Klasör / Dosya | Açıklama |
| :--- | :--- |
| `compose.yaml` | Sabit sürüm ve `sha256` digest ile sabitlenmiş 9 servis ve 3 yalıtılmış ağ tanımı |
| `.env.example` | Gizli bilgi içermeyen örnek ortam değişkenleri ve sabit IP planı |
| `config/` | Caddy (`Caddyfile`), Mosquitto (`mosquitto.conf`) ve yerel açık sertifika dizini (`certs/`) |
| `src/` | `client`, `web-app`, `sensors` ve `collector` kaynak kodları / Dockerfile'ları |
| `scripts/` | Başlatma (`up.sh`), durdurma/temizleme (`down.sh`), yalıtım, PCAP, `netem` ve ölçüm betikleri |
| `docs/` | Topoloji (`topology.md`), protokol analizi (`protocol_analysis.md`), MQTT (`mqtt.md`), senaryo (`senaryo.md`) ve hata kayıtları (`hatalar.md`) |
| `evidence/` | Sürüm/ağ/yalıtım test çıktıları ve kısa `.pcap` paket yakalama kanıtları |
| `results/` | Ham CSV/JSON ölçüm verileri (`raw/`) ve üretilen grafikler (`figures/`) |
| `contributions.md` | Kişi bazlı görev dağılımı, kod inceleme eşleri ve yapay zekâ kullanım bildirimi |
