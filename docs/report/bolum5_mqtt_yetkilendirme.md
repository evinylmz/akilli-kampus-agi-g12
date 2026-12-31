# Rapor Bölüm 5 — MQTT Yetkilendirme Testleri

> Taslak. "Bekliyor" yazan sonuçlar, testler Docker ortamında çalıştırılınca
> `evidence/` altındaki çıktılardan doldurulacak.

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
| 1 | `sensor1` kendi konusuna yazar | Kabul | **Bekliyor** |
| 2 | `sensor2` kendi konusuna yazar | Kabul | **Bekliyor** |
| 3 | Yanlış parola | Ret (`Not authorized`) | **Bekliyor** |
| 4 | Anonim bağlantı | Ret | **Bekliyor** |
| 5 | `sensor1`, `sensor2` konusuna yazar | Ret (ACL) | **Bekliyor** |
| 6 | `collector` yayın yapar | Ret (ACL) | **Bekliyor** |
| 7 | Sertifikada olmayan adla (IP) bağlantı | TLS hatası | **Bekliyor** |
| 8 | Şifresiz 1883 portu | Bağlantı reddi | **Bekliyor** |
| 9 | Collector'a ulaşan mesajlar | Yalnızca 1 ve 2 | **Bekliyor** |

## 5.3 Veri toplama

`scripts/mqtt_run.sh` iki sensörü aynı anda çalıştırır; her biri saniyede bir, toplam 65 mesaj
yollar. Collector alınma zamanını ekleyerek CSV'ye yazar.

| Sensör | Üretilen | Benzersiz alınan | Yinelenen |
| :--- | :--- | :--- | :--- |
| `sensor1` | 65 | **Bekliyor** | **Bekliyor** |
| `sensor2` | 65 | **Bekliyor** | **Bekliyor** |

## 5.4 Sınırlılıklar

- Mosquitto 2.0, yetkisiz aboneliği reddetmez; okuma yetkisini mesajı iletirken denetler.
  Yetkisiz abone "başarılı" yanıtı görse de mesaj almaz.
- Broker eski MQTT sürümlerini kapatmaz; MQTT 5.0'ı istemciler seçer.
- Parolalar ana makinede `.env` dosyasında açık metin durur. Dosya git dışındadır, ancak makineye
  erişen biri okuyabilir.
