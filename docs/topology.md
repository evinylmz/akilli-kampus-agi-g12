# Ağ Topolojisi, IP Planı ve Erişim Matrisi (Görev 2)

## 1. Alt Ağ Seçimi ve Çakışma Kontrolü

Ana makine (`Ubuntu 24.04.5 LTS / WSL2`) üzerinde `ip route` çıktısı incelendiğinde:
- Ana arayüz (`eth0`): `192.168.208.0/20` (varsayılan ağ geçidi `192.168.208.1`)
- Varsayılan Docker köprüsü (`docker0`): `172.17.0.0/16`

`10.77.0.0/16` bloğu mevcut yerel ağ, VPN veya Docker ağlarıyla çakışmadığı için şartnamede önerilen `10.77.10.0/24`, `10.77.20.0/24` ve `10.77.30.0/24` alt ağları kullanılmıştır. Ortak `default` Compose ağı devre dışı bırakılmış, tüm ağ üyelikleri açıkça tanımlanmıştır.

## 2. Ağ Topolojisi Diyagramı

```mermaid
flowchart LR
    Host["Ana Makine Tarayici - 127.0.0.1:8443"] -. "TCP 443 (istege bagli)" .-> ProxyU

    subgraph USERS["users agi: 10.77.10.0/24 (GW: 10.77.10.1)"]
        Client1["client1 - 10.77.10.11 (NET_ADMIN)"]
        Client2["client2 - 10.77.10.12"]
        ProxyU["proxy (Caddy) - 10.77.10.10 / portal.g12.test"]
    end

    subgraph DEVICES["devices agi: 10.77.20.0/24 (GW: 10.77.20.1)"]
        Sensor1["sensor1 - 10.77.20.11 (NET_ADMIN)"]
        Sensor2["sensor2 - 10.77.20.12 (NET_ADMIN)"]
        BrokerD["broker (Mosquitto) - 10.77.20.10"]
    end

    subgraph BACKEND["backend agi: 10.77.30.0/24 (GW: 10.77.30.1, internal: true)"]
        ProxyB["proxy - 10.77.30.10 (ip_forward=0)"]
        App1["app1 - 10.77.30.11:8000"]
        App2["app2 - 10.77.30.12:8000"]
        BrokerB["broker - 10.77.30.20 (ip_forward=0)"]
        Collector["collector - 10.77.30.30"]
    end

    Client1 -- "HTTPS TCP 443 (Izinli)" --> ProxyU
    Client2 -- "HTTPS TCP 443 (Izinli)" --> ProxyU
    ProxyU === ProxyB
    ProxyB -- "HTTP TCP 8000" --> App1
    ProxyB -- "HTTP TCP 8000" --> App2

    Sensor1 -- "MQTT TLS TCP 8883 (Izinli)" --> BrokerD
    Sensor2 -- "MQTT TLS TCP 8883 (Izinli)" --> BrokerD
    BrokerD === BrokerB
    Collector -- "MQTT TLS TCP 8883 (Salt Okunur)" --> BrokerB

    Client1 -. "ENGELLI (Ag Yalitimi)" .-> App1
    Sensor1 -. "ENGELLI (Ag Yalitimi)" .-> App1
```

## 3. IP ve Ağ Geçidi Planı

| Servis | `users` (`10.77.10.0/24`) | `devices` (`10.77.20.0/24`) | `backend` (`10.77.30.0/24`, `internal: true`) | Ana Makine Portu | Özel Yetki / Not |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Ağ Geçidi** | `10.77.10.1` | `10.77.20.1` | `10.77.30.1` *(dış çıkış yok)* | — | Docker bridge GW |
| `client1` | `10.77.10.11` | — | — | Yok | `NET_ADMIN` (`tc netem`) |
| `client2` | `10.77.10.12` | — | — | Yok | İkinci test istemcisi |
| `proxy` | `10.77.10.10` (`portal.g12.test`) | — | `10.77.30.10` | `127.0.0.1:8443->443/tcp` | `ip_forward=0` |
| `app1` | — | — | `10.77.30.11` | Yok | `default` rota yok |
| `app2` | — | — | `10.77.30.12` | Yok | `default` rota yok |
| `broker` | — | `10.77.20.10` | `10.77.30.20` | Yok | `ip_forward=0` |
| `sensor1` | — | `10.77.20.11` | — | Yok | `NET_ADMIN` (`tc netem`) |
| `sensor2` | — | `10.77.20.12` | — | Yok | `NET_ADMIN` (`tc netem`) |
| `collector` | — | — | `10.77.30.30` | Yok | `default` rota yok |

## 4. Katmanlı Erişim Kontrol Matrisi

| Kaynak → Hedef | Katman | Kural | Uygulama Mekanizması | Doğrulama Yöntemi |
| :--- | :--- | :--- | :--- | :--- |
| `client` → `proxy:443` | Ağ + TLS | İzinli | Ortak `users` ağı + Caddy yerel CA | `curl --cacert` ile HTTPS `200` |
| `client` → `app1/app2:8000` | Ağ (L3) | **Engelli** | Ayrı ağlar + `DOCKER-ISOLATION` + `proxy` `ip_forward=0` | `app1` ayaktayken `curl http://10.77.30.11:8000` başarısız |
| `sensor` → `app1/app2:8000` | Ağ (L3) | **Engelli** | Ayrı ağlar + `DOCKER-ISOLATION` + `broker` `ip_forward=0` | `app1` ayaktayken TCP `10.77.30.11:8000` bağlantı hatası |
| `client` → `broker:8883` | Ağ (L3) | **Engelli** | `users` ve `devices` ağları ayrık | TCP `10.77.20.10` erişilemez |
| `sensor` → `broker:8883` | Ağ + TLS + Kimlik | İzinli | Ortak `devices` ağı + Mosquitto TLS & parola | Görev 5'te MQTT 5.0 yayın testi |
| `sensor1` → `sensor2` konusu | Uygulama (MQTT ACL) | **Engelli** | Mosquitto `acl_file` konu yetkilendirmesi | Görev 5'te çapraz konu negatif testi |
| `collector` → `broker:8883` | Uygulama (MQTT ACL) | Yalnız okuma | Ortak `backend` ağı + salt okunur ACL | Görev 5'te yazma reddi testi |
