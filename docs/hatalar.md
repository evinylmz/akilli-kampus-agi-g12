# Başarısız Denemeler ve Düzeltme Kayıtları (Görev 9 / Rapor Bölüm 9)

Bu dosya, geliştirme ve doğrulama sürecinde karşılaşılan gerçek teknik hataları, kök neden analizlerini ve uygulanan düzeltmeleri belgelemektedir.

## Kayıt 1 — HTTP/1.1 Keep-Alive Bağlantı Havuzu Nedeniyle Tek İş Parçacıklı `HTTPServer` Kilitlenmesi

- **Tarih / Görev:** 2026-12-21 — Görev 2 (`scripts/test_isolation.sh` ön koşul doğrulaması)
- **Tespit Eden:** `evin_yilmaz`
- **Belirti (Hata):** `backend` ağındaki `collector` servisinden `http://10.77.30.11:8000/health` adresine yapılan sağlık kontrolünde TCP üçlü el sıkışması tamamlanmasına rağmen HTTP yanıt satırı okunurken (`self._sock.recv_into`) 3 saniyelik `TimeoutError: timed out` hatası alındı.
- **Kök Neden:** `src/web-app/app.py` başlangıç iskeletinde `protocol_version = "HTTP/1.1"` etkinleştirilmiş ancak sunucu sınıfı olarak tek iş parçacıklı (single-threaded) `http.server.HTTPServer` kullanılmıştı. HTTP/1.1 varsayılan olarak kalıcı bağlantı (`Connection: keep-alive`) kullandığından, Caddy ters vekilinin aktif sağlık kontrolü (`health_uri /health`, `health_interval 5s`) ilk TCP bağlantısını açık tutarak havuzda bekletmiş ve tek iş parçacıklı sunucuyu bu soket üzerinde bloke etmiştir. İkinci bir istemci (`collector` veya `client1` isteği) TCP kuyruğuna kabul edilse bile ilk soket kapanana kadar yanıt alamamıştır.
- **Uygulanan Düzeltme:** `src/web-app/app.py` içinde `HTTPServer` yerine eşzamanlı bağlantıları ayrı iş parçacıklarında işleyen `ThreadingHTTPServer` kullanıldı. Böylece hem Caddy'nin kalıcı sağlık kontrolü bağlantısı hem de eşzamanlı istemci/ölçüm istekleri bloklanmadan `200 OK` döndürdü.

## Kayıt 2 — Çıktı Tamponlaması Nedeniyle MQTT Testinin "Abone Olunamadı" Demesi

- **Tarih / Görev:** 2027-01-02 — Görev 5 (`scripts/test_mqtt_security.sh`, Docker'daki ilk çalıştırma)
- **Tespit Eden:** `meltem_can`
- **Belirti (Hata):** Test, hiçbir kontrol yapmadan `[HATA] collector broker'a baglanip abone olamadi.` iletisiyle durdu. Dinleyicinin günlüğünde yalnızca `Client null sending CONNECT` satırı vardı.
- **Kök Neden:** Broker günlüğü, `collector` kullanıcısının o sırada başarıyla bağlandığını gösteriyordu. Aynı dinleyici terminalsiz ve sanal terminalle (`docker run -t`) yan yana çalıştırıldı; `Subscribed` satırı yalnızca terminalli olanda göründü. `mosquitto_sub`, çıktısı bir terminale bağlı olmadığında satırları tamponda bekletiyor, betik de aradığı satırı göremiyordu. Broker ve ACL yapılandırmasında hata yoktu.
- **Uygulanan Düzeltme:** Dinleyici `-t` seçeneğiyle başlatıldı, terminalin eklediği satır sonu karakterleri (`\r`) temizlendi. Test sonraki çalıştırmada tüm kontrolleri yürüttü.

## Kayıt 3 — IP ile Bağlantı Testinde Ret Nedeninin Görünmemesi

- **Tarih / Görev:** 2027-01-02 — Görev 5 (`scripts/test_mqtt_security.sh`)
- **Tespit Eden:** `meltem_can`
- **Belirti (Hata):** Broker'a adı yerine IP adresiyle bağlanma denemesi beklendiği gibi engellendi, ancak test başarısız sayıldı. Çıktı sertifikadan söz etmiyor, yalnızca `Error: Protocol error` diyordu.
- **Kök Neden:** `mosquitto_pub`, sertifikadaki ad uyuşmazlığını bu genel iletiyle bildiriyor. Beklenen metni gevşetmek testi geçirirdi, ama bağlantının gerçekten ad doğrulaması yüzünden reddedildiğini kanıtlamazdı.
- **Uygulanan Düzeltme:** Teste, aynı broker adresine iki farklı beklenen adla TLS bağlantısı kuran bir kontrol eklendi. `broker` adı TLS 1.3 ile doğrulandı; `10.77.20.10` adı `IP address mismatch` nedeniyle reddedildi.
