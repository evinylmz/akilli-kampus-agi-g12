# Rapor Bölüm 5 — MQTT Yetkilendirme Testleri

> Sonuçlar 2027-01-02 tarihli koşulardandır. Kanıtlar: `evidence/task5_mqtt_security.txt` ve
> `evidence/task5_mqtt_data.csv`.

## 5.1 Güvenlik katmanları

Broker (`eclipse-mosquitto:2.0.20`) yalnızca TLS ile 8883 portunu dinler. Bir mesajın
kaydedilmesi için sırayla üç denetimden geçmesi gerekir:

1. **TLS:** İstemci, broker sertifikasını yerel CA ile ve `broker` adıyla doğrular.
2. **Kimlik:** Anonim erişim kapalıdır; her istemcinin ayrı kullanıcı adı ve parolası vardır.
   Broker parolaların kendisini değil, özetlerini saklar.
3. **Yetki:** Mosquitto'nun yerleşik `acl_file` yöntemi, kullanıcıları konularla sınırlar.

| Kullanıcı | Yazma | Okuma |
| :--- | :--- | :--- |
| `sensor1` | `campus/g12/sensor1/#` | yok |
| `sensor2` | `campus/g12/sensor2/#` | yok |
| `collector` | yok | iki sensörün konuları |

Ağ yalıtımı tek başına yetmez: `sensor1` broker'a erişebildiği için `sensor2` adına yayın
yapmasını ağ kuralları değil, ACL engeller.

## 5.2 Testler

Testler `scripts/test_mqtt_security.sh` ile çalışır. Yayınlar QoS 1 ile yapılır; çünkü QoS 0'da
broker yanıt vermez ve reddedilen mesaj sessizce düşer. Collector hesabıyla açık tutulan bir
dinleyici, reddedilen mesajların gerçekten iletilmediğini ayrıca gösterir.

| # | Test | Beklenen | Gözlenen |
| :--- | :--- | :--- | :--- |
| 1 | `sensor1` kendi konusuna yazar | Kabul | Kabul edildi |
| 2 | `sensor2` kendi konusuna yazar | Kabul | Kabul edildi |
| 3 | Yanlış parola | Ret (`Not authorized`) | `Not authorized` |
| 4 | Anonim bağlantı | Ret | `Not authorized` |
| 5 | `sensor1`, `sensor2` konusuna yazar | Ret (ACL) | `Publish 1 failed: Not authorized` |
| 6 | `collector` yayın yapar | Ret (ACL) | `Publish 1 failed: Not authorized` |
| 7 | Sertifikada olmayan adla (IP) bağlantı | TLS hatası | `IP address mismatch`; aynı adreste `broker` adı TLS 1.3 ile doğrulandı |
| 8 | Şifresiz 1883 portu | Bağlantı reddi | `Connection refused` |
| 9 | Collector'a ulaşan mesajlar | Yalnızca 1 ve 2 | Yalnızca 1 ve 2 |

## 5.3 Veri toplama

`scripts/mqtt_run.sh` iki sensörü aynı anda çalıştırır; her biri saniyede bir, toplam 65 mesaj
yollar. Collector alınma zamanını ekleyerek CSV'ye yazar.

| Sensör | Üretilen | Benzersiz alınan | Yinelenen | Süre (sn) | Medyan gecikme (ms) | p95 gecikme (ms) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `sensor1` | 65 | 65 | 0 | 64,0 | 1,72 | 2,75 |
| `sensor2` | 65 | 65 | 0 | 64,0 | 2,07 | 2,44 |

Koşu P0 profilinde (ağ bozması yok) ve QoS 1 ile yapılmıştır. Süre, ilk ve son mesajın
gönderilme zamanları arasındaki farktır. Bu tek koşu işlevi doğrular; profil ve QoS
karşılaştırması Görev 6 ölçümlerinde yapılır.

## 5.4 Sınırlılıklar

- Mosquitto 2.0, yetkisiz aboneliği reddetmez; okuma yetkisini mesajı iletirken denetler.
  Yetkisiz abone "başarılı" yanıtı görse de mesaj almaz.
- Broker eski MQTT sürümlerini kapatmaz; MQTT 5.0'ı istemciler seçer.
- Parolalar ana makinede `.env` dosyasında açık metin durur. Dosya git dışındadır, ancak makineye
  erişen biri okuyabilir.
