# Kampüs senaryosu ve sentetik veriler (Görev 9)

Kampüsteki bir derslik ile kütüphane izlenir. Öğrenciler web portalını HTTPS ile kullanır;
iki sensör saniyede bir ölçüm yayımlar, collector bunları kaydeder.
Veriler gerçek ölçüm değildir, `src/sensors/sensor.py` içinde üretilir.

| | `sensor1` | `sensor2` |
| :--- | :--- | :--- |
| Yer | Derslik | Kütüphane |
| `value` | Sıcaklık (°C) | Dolu koltuk sayısı |
| Dağılım | Normal, ortalama 24,0, standart sapma 0,8 | Binom, 120 koltuk, doluluk olasılığı 0,35 |
| Beklenen ortalama / standart sapma | 24,0 / 0,8 | 42 / 5,2 |
| Değer türü | Sürekli, iki ondalık | Tam sayı, 0–120 |

**Neden farklı dağılımlar?** Sıcaklık bir ortalamanın çevresinde sürekli değişen bir
büyüklüktür. Doluluk ise sayımdır: her koltuk ya doludur ya boştur.

**Basitleştirme:** Ardışık değerler birbirinden bağımsız üretilir. Gerçekte sıcaklık ve
doluluk bir saniyede bu kadar değişmez. Ağ ölçümleri değere değil, mesajın ulaşıp
ulaşmadığına ve gecikmesine baktığı için bu sonucu etkilemez.

Rastgele üreteç sabit tohumla başlar. Bu yüzden her koşuda aynı değer dizisi gönderilir ve
profiller arasındaki fark veriden kaynaklanmaz.

## Hipotez önerileri (ekip onayı bekliyor)

Kesinleşen iki hipotez, ölçümlerden **önce** `docs/hipotezler.md` dosyasına yazılıp commit
edilmelidir; `run_http.sh` bu dosya olmadan gerçek ölçüme başlamaz. Sayılar öneridir.

1. **HTTP:** P1 profilinde (50 ms) HTTP p95 süresi, P0'a göre en az 100 ms artar.
   Gerekçe: her istek yeni bağlantı açar; TCP, TLS 1.3 ve HTTP için istemcinin en az üç kez
   paket gönderip yanıt beklemesi gerekir ve gecikme her seferinde eklenir.
2. **MQTT:** P2 profilinde (50 ms, %1 kayıp) QoS 0 ve QoS 1'in benzersiz teslim oranları
   arasındaki fark 1 yüzde puanından azdır.
   Gerekçe: MQTT, TCP üzerinde çalışır. Kaybolan paketi QoS 0'da da TCP yeniden gönderir;
   kayıp, teslim oranından çok p95 gecikmesini etkiler.
