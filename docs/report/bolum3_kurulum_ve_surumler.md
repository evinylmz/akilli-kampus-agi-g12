# Rapor Bölüm 3 — Kurulum, Yeniden Üretilebilirlik ve Sürümler

## 3.1 Deney Ortamı ve Donanım/Yazılım Sürümleri

Tüm ağ deneyleri, Linux çekirdeğinin ağ ad alanları (`netns`), sanal köprüleri (`bridge`), paket filtreleme (`netfilter/iptables`) ve trafik biçimlendirme (`tc netem` / `sch_netem`) alt sistemlerinin eksiksiz çalışması için tek bir Linux sanal makinesi (`Ubuntu 24.04.5 LTS`, WSL2 `6.6.87.2`) üzerinde yürütülmüştür. Aynı Linux çekirdeği ve sistem saati paylaşıldığından konteynerler arası zaman damgası karşılaştırmalarında saat kayması (clock skew) oluşmamaktadır.

`scripts/collect_task1_evidence.sh` betiğiyle kayıt altına alınan (`evidence/task1_versions.txt`) ortam bileşenleri aşağıda özetlenmiştir:

| Katman / Bileşen | Sürüm / Yapılandırma Bilgisi |
| :--- | :--- |
| **İşletim Sistemi** | Ubuntu 24.04.5 LTS (Noble Numbat) |
| **Linux Çekirdeği** | `6.6.87.2-microsoft-standard-WSL2` (`x86_64`, `sch_netem` modülü etkin) |
| **Sanal Donanım** | 4 sanal CPU (`nproc=4`), 5.8 GiB RAM (`~6 GB` tahsisli) |
| **Docker Engine** | `29.10.2` (build `57d3ebd`) |
| **Docker Compose** | `v5.8.1` |
| **Ana Makine Ağ Araçları** | `iproute2-6.1.0` (`ip`, `tc`), `libbpf 1.3.0`, `git 2.43.0` |
| **Deney İstemcisi (`client1/2`)** | Python `3.12.8`, `curl 7.88.1`, `OpenSSL 3.0.22`, `DiG 9.18.49`, `tcpdump 4.99.3` (`libpcap 1.10.3`) |

## 3.2 İmaj Sabitleme (Digest Pinning) Yaklaşımı

Tekrarlanabilir bilimsel deney ilkesi gereği `compose.yaml` ve `Dockerfile` dosyalarının hiçbirinde değişken `latest` etiketi kullanılmamıştır. Yalnızca sürüm etiketi belirtmek dahi kayıt defterinde (registry) aynı etiketin farklı bir derlemeyle üzerine yazılması durumunda davranış farkı yaratabileceğinden, kullanılan üç temel imaj hem sürüm etiketi hem de değişmez **SHA-256 içerik özeti (`digest`)** ile sabitlenmiştir:

- **Ters Vekil (`proxy`):** `caddy:2.8.4-alpine@sha256:af32e97399febea808609119bb21544d0265c58a02836576e32a2d082c262c17`
- **MQTT Aracısı (`broker`):** `eclipse-mosquitto:2.0.20@sha256:21421af7b32bf9ce508e9090c8eb13bb81f410ca778dc205506180a6f862d0eb`
- **Uygulama, Sensör, Collector ve İstemci Tabanı:** `python:3.12.8-slim-bookworm@sha256:2199a62885a12290dc9c5be3ca0681d367576ab7bf037da120e564723292a2f0`

Aynı Python taban imajının tüm yardımcı servislerde paylaşılması sayesinde ilk kurulumda (internet bağlantısı gerektiren tek aşama) indirilen katman boyutu en aza indirilmiş; imajlar önbelleğe alındıktan sonra ortam tamamen çevrimdışı çalışabilir hale gelmiştir.

## 3.3 Gizli Bilgi Yönetimi ve Tek Komutla Yaşam Döngüsü

Kaynak kod deposuna gerçek parola, özel anahtar (`*.key`) veya yerel sertifika (`*.crt`, `*.pem`) eklenmemiştir. Depoda yalnızca yapılandırma şablonu (`.env.example`) bulunur.

Temiz bir proje kopyasından tüm sistemi tek adımda ayağa kaldıran `./scripts/up.sh` betiği şu adımları otomatik yürütür:
1. Yerelde `.env` dosyası yoksa `.env.example` şablonunu kopyalar ve `openssl rand -hex 12` ile yerel test parolaları üretir.
2. `docker compose config --quiet` komutuyla şema ve ortam değişkeni doğrulamasını gerçekleştirir (`evidence/task1_compose_config.txt`).
3. `docker compose up -d --build` ile 9 servisi ve 3 ayrık sanal ağı başlatır (`evidence/task1_running_services.txt`).
4. Caddy kendi yerel PKI otoritesini oluşturduğunda **yalnızca açık kök sertifikayı** (`/data/caddy/pki/authorities/local/root.crt`) ana makinedeki `config/certs/caddy-ca.crt` konumuna çıkarır; istemci konteynerler bu dizini salt okunur (`:ro`) bağlar. Kök CA özel anahtarı (`root.key`) hiçbir zaman `proxy` konteynerinin özel `caddy_data` birimi dışına çıkarılmaz.

Deney ortamını durdurmak için `./scripts/down.sh`, tüm birimleri (volumes) ve yerel sertifikaları silerek sıfırdan temiz kurulum durumuna dönmek için `./scripts/down.sh --clean` komutu kullanılır. Ayrıca `./scripts/build_submission_zip.sh` betiği teslim arşivini oluştururken `.env`, `*.key`, `*.crt` ve `passwd` dosyalarının arşive girmediğini otomatik denetler.
