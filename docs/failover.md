# Caddy HTTPS ve kesinti deneyi

Caddy, `portal.g12.test` adresinde yerel CA ile HTTPS sağlar.
İstemci bağlantıyı CA sertifikasıyla doğrular. Caddy, istekleri
round-robin politikasıyla `app1` ve `app2` arasında dağıtır.
Her iki uygulamanın `/health` adresi iki saniyede bir kontrol edilir.
Caddy ile `app1` ve `app2` arasındaki bağlantılar HTTP kullanır ve bu bağlantılardaki trafik şifrelenmez.

## Deney ve sonuçlar

`client1` üzerinden saniyede bir HTTPS isteği gönderildi ve istek
zaman aşımı bir saniye olarak ayarlandı. Her 90 saniyelik tekrarda
`app1` 30. saniyede durduruldu ve 60. saniyede yeniden başlatıldı.

| Tekrar | Başarılı istek | Başarısız istek | İlk beş ardışık başarı | `app1` ilk başarılı dönüşü |
| --- | ---: | --- | --- | --- |
| 1 | 89/90 | 33. saniye, zaman aşımı | 34–38. saniyeler | 63. saniye |
| 2 | 89/90 | 33. saniye, zaman aşımı | 34–38. saniyeler | 62. saniye |
| 3 | 89/90 | 32. saniye, HTTP 502 | 33–37. saniyeler | 63. saniye |

Toplam 270 isteğin 267'si başarılı oldu (%98,89). `app1` kapalıyken
başarılı istekleri `app2` karşıladı. Üç tekrarda da ilk beş ardışık
başarılı isteğin başlangıcında yanıt veren örnek `app2` idi.

Ham veriler ve proxy logları
`results/raw/failover-20261222T123403Z-1036/` altında yer alır.

## İlk deneme ve düzeltme

İlk betik her istek için ayrı bir `docker compose exec` çalıştırıyordu.
Bu ek süre birikti ve 50. saniye için planlanan bir istek, ilk istekten
60,85 saniye sonra gönderildi. İstek döngüsü `client1` içinde tek bir
Bash oturumuna taşındı ve üç tekrar yeniden çalıştırıldı. Düzeltilen
deneyde ortalama istek aralığı 0,989–0,990 saniye, ölçülen en uzun
aralık 1,023 saniyeydi.

app1 durdurma işlemi tamamlandıktan sonra ilk beş ardışık başarılı isteğin başladığı ana kadar geçen süre üç tekrarda sırasıyla yaklaşık 1,31 sn, 1,41 sn ve 0,33 sn olarak hesaplandı. Ortalama 1,02 sn, min–maks aralığı 0,33–1,41 sn oldu. Deney başlangıcının mutlak zaman damgası olay dosyasında bulunmadığı için başlangıç zamanı 10. saniyede gönderilen isteğin zaman damgasından tahmin edildi.


## Kesinti grafiği ve özet tablo

[Kesinti zaman grafiği](../results/figures/kesinti_zaman.png), üç tekrarda
hangi saniyelerde isteklerin başarılı olduğunu gösterir.
[Kesinti özet tablosu](../results/summary/kesinti_ozet.csv), her tekrarın
istek sayısını, başarısız istek sayısını ve toparlanma süresini içerir.
