# Rapor Bölüm 1 — Problem ve Senaryo

> Taslak. Hipotezler ekipçe kesinleşince 1.3 doldurulacak.

## 1.1 Problem

Bir kampüs ağında web hizmeti ile IoT cihazları aynı altyapıyı paylaşır. Ele geçirilen bir
sensörün web sunucularına ulaşması veya başka bir sensör adına veri göndermesi önlenmelidir.
Ayrıca ağ yavaşladığında, paket kaybettiğinde veya bir sunucu durduğunda hizmetin ne kadar
etkilendiği ölçülebilmelidir.

## 1.2 Senaryo

Bir derslik ile kütüphane izlenmektedir. `sensor1` derslik sıcaklığını, `sensor2` kütüphanedeki
dolu koltuk sayısını saniyede bir yayımlar. Öğrenciler portala HTTPS ile bağlanır. Veriler
sentetiktir: sıcaklık normal dağılımdan (ortalama 24,0 °C, standart sapma 0,8), doluluk binom
dağılımından (120 koltuk, olasılık 0,35) üretilir. İlki sürekli bir ölçüm, ikincisi bir sayımdır.

Ardışık değerler bağımsız üretilir; bu, gerçek ortama göre bir basitleştirmedir. Ağ ölçümleri
yalnızca teslim ve gecikmeye baktığı için sonuçları etkilemez.

## 1.3 Hipotezler

**[Ekip kararı bekleniyor — öneriler: `docs/senaryo.md`]**
