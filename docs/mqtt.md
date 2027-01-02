# MQTT broker: TLS, kullanıcılar ve ACL (Görev 5)

Broker `eclipse-mosquitto:2.0.20` ile çalışır ve yalnızca TLS 8883 portunu dinler.
Ana makineye port açmaz, şifresiz 1883 dinleyicisi yoktur.

## Kurulum

`./scripts/up.sh` gerekli her şeyi yapar. Yalnızca MQTT tarafını yenilemek için:

```bash
./scripts/mqtt_setup.sh                 # .env parolalarını broker'a uygular
./scripts/mqtt_setup.sh --renew-certs   # yeni CA ve sunucu sertifikası üretir
```

| Veri | Nerede durur |
| :--- | :--- |
| Parolalar | Yalnızca yerel `.env` (git dışında) |
| Parola özetleri ve sunucu özel anahtarı | `g12_mqtt_secrets` volume'u, yalnızca broker'a bağlı |
| CA özel anahtarı | Saklanmaz; sertifika imzalanınca silinir |
| Açık CA sertifikası | `config/certs/mqtt-ca.crt` (git dışında) |

İstemciler sunucuya `broker` adıyla bağlanmalıdır. Sertifikada yalnızca bu ad
bulunur; IP ile bağlanınca ad doğrulaması başarısız olur.

## Yetkiler

ACL yöntemi, Mosquitto 2.0'ın yerleşik `acl_file` seçeneğidir; ayrı eklenti kullanılmaz.
Kurallar `config/mosquitto/aclfile` içindedir. Listede olmayan erişim reddedilir.

| Kullanıcı | Yazma | Okuma |
| :--- | :--- | :--- |
| `sensor1` | `campus/g12/sensor1/#` | yok |
| `sensor2` | `campus/g12/sensor2/#` | yok |
| `collector` | yok | `campus/g12/sensor1/#`, `campus/g12/sensor2/#` |

- Mosquitto 2.0, `acl_file` ile abonelik isteğini reddetmez; okuma yetkisini mesajı
  iletirken denetler. Yetkisiz bir abone "başarılı" yanıtı görse de mesaj almaz.
- Yetkisiz yayında MQTT 5.0 istemcisi, QoS 1 ile `Not authorized` yanıtını görür.
  QoS 0'da yanıt olmadığı için mesaj sessizce düşer.
- Mosquitto 2.0'da eski MQTT sürümlerini kapatan bir ayar yoktur. MQTT 5.0'ı
  istemciler seçer (`mosquitto_pub -V mqttv5`; sensör ve collector kodunda da seçilmelidir).

## Sensörler ve collector

`sensor1`, `sensor2` ve `collector` konteynerleri açılışta boşta bekler. Veri üretimini
`scripts/mqtt_run.sh` başlatır; böylece her satır belirli bir deneye aittir.

```bash
./scripts/mqtt_run.sh                              # Görev 5 kanıtı, yaklaşık 80 sn
./scripts/mqtt_run.sh P1 0 2 120 <klasör>/messages.csv   # Görev 6: profil, QoS, tekrar, mesaj, CSV
```

- Konu: `campus/g12/<sensör>/<experiment_id>`. Collector yalnızca kendi koşusunun iki
  konusuna abone olur; önceki koşudan kalan mesaj karışmaz.
- Mesaj: `sensor_id`, `seq`, `sent_at` (UTC), `value`. Değerlerin anlamı: [`senaryo.md`](senaryo.md).
- CSV sütunları `contributions.md` Bölüm 4'teki sözleşmeyle aynıdır. Collector bozuk mesajı ve
  gövdesindeki kimliği konuyla uyuşmayan mesajı kaydetmez; yinelenenleri elemez.
- `latency_ms = received_at - sent_at`. Konteynerler aynı makinenin saatini kullandığı için
  iki zaman karşılaştırılabilir.
- Son mesajdan sonra 15 saniye beklenir. Her koşu yeni bir deney kimliği alır, retain kapalıdır.
- Betik ağ kuralı uygulamaz; profil yalnızca CSV'ye yazılan etikettir. P1 ve P2 için önce
  `scripts/netem/netem.sh` iki sensörde de çalıştırılmalıdır.
- Parolalar `compose.yaml` içine yazılmaz: `collect_task1_evidence.sh`, `docker compose config`
  çıktısını repoya kaydettiği için oradan sızardı. Koşu anında ortam değişkeniyle aktarılır.

## Test

```bash
./scripts/test_mqtt_security.sh
```

Betik iki izinli yayını ve şu yasak durumları dener: yanlış parola, anonim bağlantı,
başka sensörün konusuna yazma, collector'ın yayın yapması, IP ile bağlantı ve 1883 portu.
IP testinde ret nedeninin sertifikadaki ad uyuşmazlığı olduğu ayrıca gösterilir.
Collector hesabıyla açılan bir dinleyici, yalnızca izinli iki mesajın iletildiğini denetler.
Çıktı `evidence/task5_mqtt_security.txt` dosyasına yazılır.
