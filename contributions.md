# Katkı Dökümü — Akıllı Kampüs Ağı (Grup 12)

## 1. Ekip ve Görev Dağılımı

| Üye | Sorumlu Olduğu Görevler | Git Branch | Temel Çıktılar |
| :--- | :--- | :--- | :--- |
| **Evin Yılmaz** | Görev 1, 2, 3 (Altyapı, Ağ Yalıtımı, DNS & PCAP) | `feat/network-compose` | `compose.yaml`, `.env.example`, `scripts/up.sh` / `down.sh`, client imajı, topoloji, `evidence/` (PCAP, ip addr/route, negatif erişim testleri) |
| **Elif Özdemir** | Görev 4, 8 (Caddy HTTPS, Web Uygulaması, Kesinti) | `feat/caddy-failover` | `config/caddy/`, `src/web-app/`, `scripts/failover.sh`, kesinti ham verisi ve proxy logları |
| **Meltem Can** | Görev 5, 9 senaryo tasarımı (MQTT 5.0 + TLS, ACL, Sensör/Collector) | `feat/mqtt-iot` | `config/mosquitto/`, `src/sensors/`, `src/collector/`, kullanıcı/parola oluşturma betiği |
| **Oğuzhan Hekimoğlu** | Görev 6, 7 (Ölçüm Betikleri, `tc netem`, Analiz & Grafikler) | `feat/netem-benchmark` | `scripts/netem/`, `scripts/bench/`, `scripts/analyze.py`, `results/` (kesinti grafiği dahil tüm grafikler) |

## 2. Görev Bazlı Kontrol Listesi

### Evin Yılmaz — Altyapı, Ağ Planı ve Protokol İncelemesi (Görev 1, 2, 3)
- [x] Linux ve Docker/Compose sürümlerinin kaydedilmesi; sabit sürüm etiketli (mümkünse digest'li, `latest` yok) `compose.yaml`.
- [x] `.env.example` ve tek komutla açan/kapatan başlatma–durdurma betikleri; README'de kurulum, çalıştırma, durdurma ve temizleme adımları.
- [x] `client1`/`client2` imajı (`dig`, `curl`, `tcpdump`, `ping` içerir).
- [x] `users`, `devices` ve `backend` (`internal: true`) ağlarının açık üyelikle tanımlanması; ortak varsayılan ağ yok, app ve broker için host portu yok.
- [x] Deney bileşenlerine yalnızca gerekli yerde `NET_ADMIN` yetkisi (Oğuzhan ile birlikte).
- [x] Topoloji çizimi, `docker network inspect`, `ip addr` / `ip route` çıktıları.
- [x] İki doğrudan erişim yasağının testi (client → app, sensor → app), hedefler ayaktayken.
- [x] `portal.g12.test` takma adı ve `dig` ile Docker yerleşik DNS çözümlemesi; DHCP/yetkili DNS olmadığının açıklaması.
- [x] ARP + TCP üçlü el sıkışma PCAP'i; TLS el sıkışma PCAP'i (Elif'in Caddy kurulumu sonrası gerekirse yenilenecek).

### Elif Özdemir — HTTPS, Web Servisleri ve Kesinti Deneyi (Görev 4, 8)
- [x] `app1`/`app2`: aynı web uygulaması; `/health` → 200, ana yanıt örnek kimliğini gösterir.
- [x] Caddy yerel CA ile HTTPS sonlandırma ve `app1`/`app2` yük dağıtımı.
- [x] Yalnızca CA sertifikasının istemciye verilmesi (CA özel anahtarı kopyalanmaz); `curl --cacert` ile doğrulama kanıtı (`curl -k` kullanılmaz).
- [x] Backend trafiği HTTP ise şifrelenmediğinin raporda açıkça yazılması.
- [x] Aktif sağlık kontrolü ve belgelenmiş yük dağıtım politikası.
- [x] Kesinti deneyi: saniyede 1 istek, 1 sn timeout; 30. sn `app1` durdur, 60. sn başlat, 90. sn bitir; 3 tekrar.
- [x] Olay zamanları, proxy logu, örnek kimlikleri ve başarısız istek sayısı; toparlanma süresinin hesaplanması.

### Meltem Can — IoT İletişimi, MQTT Güvenliği ve Senaryo (Görev 5, 9)
- [x] Kampüs kullanım senaryosunun seçilmesi; iki sensörün sentetik veri dağılımı ve farkının tasarlanması.
- [x] Mosquitto: MQTT 5.0, TLS (8883), anonim erişim kapalı, ayrı kullanıcılar, konu tabanlı ACL (`campus/g12/sensor1/...`, `campus/g12/sensor2/...`).
- [x] Seçilen Mosquitto sürümünün ACL yönteminin belgelenmesi.
- [x] Test kullanıcılarını ve parolaları yerelde oluşturan betik/yönerge (gerçek parola repoya girmez).
- [x] `sensor1`/`sensor2`: saniyede bir JSON (`sensor_id`, `seq`, `sent_at`, `value`); CA ve sunucu adı doğrulaması açık.
- [x] Collector: iki konuyu okur, alınma zamanını da CSV'ye yazar (sütunlar Bölüm 4'teki sözleşmeye uygun).
- [x] En az 60 sn veri; yanlış parola, başka sensörün konusuna yazma ve collector yetkisiz yayın negatif testleri.

### Oğuzhan Hekimoğlu — Ölçüm Aracı, `tc netem` ve Analiz (Görev 6, 7)
- [ ] Ölçüm ve analiz betiklerinin, servisler hazır olmadan önce sahte verilerle geliştirilmesi.
- [ ] HTTP ölçümü: her profilde 3 tekrar × (10 ısınma + 100 istek), 200 ms aralık, 5 sn timeout, HTTP/1.1; bağlantı yeniden kullanım tercihinin raporlanması.
- [ ] MQTT ölçümü: 3 profil × 2 QoS × 3 tekrar = 18 koşu; sensör başına 120 mesaj, sonrasında 15 sn bekleme, retain kapalı, her koşuda yeni deney kimliği.
- [ ] `tc netem` P0, P1 (50 ms), P2 (50 ms, %1 kayıp) profilleri yalnızca doğru çıkış arayüzünde; her profil öncesi temizlik, qdisc çıktıları, önce/sonra ping.
- [ ] Başarı oranı, medyan, p95 (`ceil(0.95 × n)` yöntemi), benzersiz teslim oranı ve yinelenme sayısı; her tekrar ayrı, ardından ortalama ve min–maks.
- [ ] Grafikler: HTTP p95 + başarı oranı, MQTT QoS karşılaştırması, kesinti boyunca saniyelik HTTP başarı durumu (Elif'in verisinden).

## 3. Ortak Görevler (Görev 9 & 10)
- [ ] İki ölçülebilir hipotezin **testlerden önce** birlikte yazılıp commit edilmesi (commit tarihi kanıt olur).
- [ ] Herkesin kendi alanından en az bir başarısız deneme + düzeltme kaydı tutması (`docs/hatalar.md`).
- [ ] 10–15 sayfalık `rapor.pdf` (bölüm sahipleri aşağıda).
- [ ] 8–10 dakikalık, komutların okunaklı gösterildiği video.
- [ ] Herkesin her testi canlı yeniden çalıştırabilmesi (savunma provası).
- [ ] `BA_2026_2027_grup12.zip` teslim paketinin kontrolü (gizli anahtar, gerçek parola, VM diski, imaj yok).

## 4. Arayüz Sözleşmesi (ilk hafta kesinleşecek)

Collector çıktısı ile analiz betiği aynı sütunları kullanır. Değişiklik yalnızca Meltem ve Oğuzhan'ın onayıyla yapılır; ayrıntılar `docs/` altında tutulur.

| Veri | Alanlar |
| :--- | :--- |
| Sensör mesajı (JSON) | `sensor_id`, `seq`, `sent_at`, `value` |
| MQTT alım kaydı (CSV) | `experiment_id`, `repeat`, `profile`, `qos`, `sensor_id`, `seq`, `sent_at`, `received_at`, `latency_ms` |
| HTTP ölçüm kaydı (CSV) | `experiment_id`, `repeat`, `profile`, `timestamp`, `status_code`, `http_version`, `success`, `timeout`, `duration_ms`, `instance_id` |

## 5. Bağımlılıklar ve Çalışma Sırası

1. Evin `compose.yaml` iskeletini ve ağları ilk önce `main`'e alır; diğerleri o zamana kadar kendi servislerini yerelde geliştirir.
2. Elif'in Caddy/HTTPS kurulumu → Evin'in TLS PCAP'i ve Oğuzhan'ın HTTP ölçümleri.
3. Meltem'in broker + collector kurulumu → Oğuzhan'ın MQTT ölçümleri.
4. Hipotezler commit edildikten sonra ölçümler başlar.

## 6. Kod İnceleme Eşleri

`main`'e doğrudan push yapılmaz; her değişiklik pull request ile gelir ve eşi tarafından incelenir. Böylece herkes başkasının kodunu da savunabilir.

| Yazan | İnceleyen |
| :--- | :--- |
| Evin Yılmaz | Oğuzhan Hekimoğlu |
| Oğuzhan Hekimoğlu | Evin Yılmaz |
| Elif Özdemir | Meltem Can |
| Meltem Can | Elif Özdemir |

## 7. Rapor Bölüm Sahipleri

Editör (birleştirme, biçim, kaynakça): **[seçilecek]**

| # | Bölüm | Sorumlu |
| :--- | :--- | :--- |
| 1 | Problem ve iki hipotez | Meltem (senaryo) + herkes (hipotezler) |
| 2 | Topoloji, IP planı ve erişim matrisi | Evin |
| 3 | Kurulum ve sürümler | Evin |
| 4 | DNS/TCP/TLS paket açıklamaları | Evin |
| 5 | MQTT yetkilendirme testleri | Meltem |
| 6 | Deney yöntemi ve metrikler | Oğuzhan |
| 7 | Grafiklerle sonuçlar | Oğuzhan |
| 8 | Kesinti analizi | Elif |
| 9 | Hatalı deneme, düzeltme ve sınırlılıklar | Herkes kendi alanından |
| 10 | Katkılar, kaynaklar, yapay zekâ desteği | Editör |

## 8. Video Akışı

| Süre | Konu | Sunan |
| :--- | :--- | :--- |
| ~1 dk | Mimari | Evin |
| ~2 dk | HTTPS ve DNS | Elif + Evin |
| ~2 dk | MQTT ve yasak erişim | Meltem + Evin |
| ~2 dk | Ağ bozulması ve grafikler | Oğuzhan |
| 1–3 dk | Sunucu kesintisi ve sonuçlar | Elif |

## 9. Yapay Zekâ Kullanımı

Yapay zekâ ile üretilen veya düzenlenen her kod/metin buraya işlenir; ilgili kişi o kodu savunabilmelidir.

| Üye | Dosya / Bölüm | Araç | Nasıl kullanıldı |
| :--- | :--- | :--- | :--- |
| Evin Yılmaz | `contributions.md` | Antigravity | Görev dağılımının PDF ile karşılaştırılması ve dosyanın yeniden düzenlenmesi |
| Elif Özdemir | `src/web-app/`, `config/caddy/Caddyfile`, `scripts/failover.sh`, `docs/failover.md` | ChatGPT | İlk kod ve yapılandırma taslakları, Docker ve HTTPS test adımları, deney betiğinin zamanlama düzeltmesi ve ölçüm sonuçlarının raporlanması için kullanıldı. Komutları kendi ortamımda çalıştırdım ve sonuçları gerçek CSV ve log kayıtlarından kontrol ettim. |
| Meltem Can | `config/mosquitto/`, `src/sensors/`, `src/collector/`, `scripts/mqtt_setup.sh`, `scripts/mqtt_run.sh`, `scripts/test_mqtt_security.sh`, `docs/mqtt.md`, `docs/senaryo.md`, Rapor Bölüm 1 (senaryo) ve 5, `compose.yaml` (broker, sensör, collector) | Claude Code | Broker TLS, kullanıcı ve ACL yapılandırması, sensör ve collector kodu, koşu ve test betikleri, senaryo ile rapor metinlerinin ilk taslağı |
| Evin Yılmaz | `compose.yaml`, `scripts/`, `docs/`, `README.md` | Antigravity | Görev 1–2–3 Compose ağ mimarisi, otomatik yalıtım/güvenlik/PCAP betikleri ve Rapor Bölüm 2–3–4 taslak dokümantasyonu |
| Oğuzhan Hekimoğlu | `scripts/netem/`, `scripts/bench/`, `scripts/analyze.py`, `scripts/analyze.sh`, `scripts/test_analyze.py`, `src/analysis/`, README'nin ölçüm bölümü | Claude | Ağ bozma, HTTP ve MQTT ölçüm, analiz ve grafik betiklerinin yazılması ve kısa denemeyle test edilmesi |
