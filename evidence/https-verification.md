# Görev 4 — HTTPS doğrulama kaydı

2 Ocak 2027 tarihinde, `main` üzerindeki `de106a9` commit'inden
açılan çalışma dalında güncel `compose.yaml` ile `app1`, `app2`,
`proxy` ve `client1` başlatıldı.

Caddy'nin açık CA sertifikası `client1` içine kopyalandı.
İstekler `curl --cacert /tmp/verification-ca.crt` ile gönderildi.

| İstek | Yol | Yanıt | HTTP |
| --- | --- | --- | --- |
| 1 | `/` | `instance=app2` | 200 |
| 2 | `/` | `instance=app1` | 200 |
| 3 | `/` | `instance=app2` | 200 |
| 4 | `/` | `instance=app1` | 200 |
| 5 | `/health` | `OK` | 200 |
