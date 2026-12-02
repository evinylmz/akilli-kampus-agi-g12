# Katkı Dökümü — Akıllı Kampüs Ağı (Grup 12)

## 1. Ekip ve Görev Dağılımı

| Üye | Sorumlu Olduğu Görevler | Git Branch | Temel Çıktılar |
| :--- | :--- | :--- | :--- |
| **Evin Yılmaz** | Görev 1, 2, 3 (Altyapı, Ağ Yalıtımı, DNS & PCAP) | eat/network-compose | compose.yaml, .env.example, topoloji, evidence/ (PCAP, ip addr/route, negatif erişim testleri) |
| **Elif Özdemir** | Görev 4, 8 (Caddy HTTPS, Web Uygulaması, Failover) | eat/caddy-failover | config/caddy/, src/web-app/, scripts/failover.sh |
| **Meltem Can** | Görev 5, 9 (Mosquitto MQTT 5.0 + TLS, ACL, Sensör/Collector) | eat/mqtt-iot | config/mosquitto/, src/sensors/, src/collector/ |
| **Oğuzhan Hekimoğlu** | Görev 6, 7 (Ölçüm Betikleri, 	c netem, Analiz & Grafikler) | eat/netem-benchmark | scripts/netem/, scripts/bench/, scripts/analyze.py, esults/ |

## 2. Görev Bazlı Kontrol Listesi

### Evin Yılmaz — Altyapı, Ağ Planı ve Protokol İncelemesi (Görev 1, 2, 3)
- [ ] Linux ve Docker/Compose sürümlerinin kaydedilmesi, sabit imaj etiketleriyle compose.yaml hazırlanması.
- [ ] users, devices ve ackend (internal: true) ağlarının tanımlanması ve yalıtımın test edilmesi.
- [ ] portal.g12.test DNS çözümlemesi, ARP, TCP üçlü el sıkışma ve TLS el sıkışma PCAP kanıtlarının alınması.

### Elif Özdemir — HTTPS, Web Servisleri ve Kesinti Deneyi (Görev 4, 8)
- [ ] Caddy yerel CA ile HTTPS sonlandırma ve pp1/pp2 yük dağıtımı (/health 200 yanıtı).
- [ ] curl --cacert ile güvenli doğrulama kanıtı (curl -k kullanmadan).
- [ ] 30-60-90 sn pp1 kesinti (failover) deneyinin 3 tekrarla yürütülmesi ve loglanması.

### Meltem Can — IoT İletişimi, MQTT Güvenliği ve Senaryo (Görev 5, 9)
- [ ] Mosquitto MQTT 5.0 + TLS, ayrı kullanıcılar ve konu tabanlı ACL (campus/g12/sensor1/..., sensor2/...).
- [ ] sensor1/sensor2 sentetik veri üreticileri ve CSV'ye yazan collector servisi.
- [ ] Yanlış parola, çapraz konu yazma ve yetkisiz yayın (ACL) negatif test kanıtları.

### Oğuzhan Hekimoğlu — Ölçüm Aracı, 	c netem ve Analiz (Görev 6, 7)
- [ ] HTTP (3 profil × 3 tekrar × 100 istek) ve MQTT (3 profil × 2 QoS × 3 tekrar) ölçüm betikleri.
- [ ] 	c netem P0, P1 (50 ms), P2 (50 ms, %1 kayıp) profilleri ve qdisc çıktıları.
- [ ] Medyan, p95, başarı/teslim oranı hesaplamaları ve en az 3 açıklamalı grafik.

## 3. Ortak Görevler (Görev 9 & 10)
- [ ] İki ölçülebilir hipotez ve en az bir başarısız deneme + düzeltme kaydı.
- [ ] 10–15 sayfalık apor.pdf ve 8–10 dakikalık canlı komut gösterimli video.
- [ ] BA_2026_2027_grup12.zip teslim paketinin kontrolü.
