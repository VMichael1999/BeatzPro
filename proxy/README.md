# Proxy CORS para BeatzPro web

El navegador bloquea las llamadas directas a YouTube (CORS) y no deja fijar
`Origin`, `Cookie` ni `User-Agent`. Este servidor las hace en su lugar.

```bash
node proxy/server.mjs
```

| Variable          | Por defecto                                        |
| ----------------- | -------------------------------------------------- |
| `PORT`            | `8787`                                             |
| `ALLOWED_ORIGIN`  | `*` (en producción pon el dominio de la web)       |
| `ALLOWED_HOSTS`   | `youtube.com,googlevideo.com,googleapis.com,lrclib.net` |

La web se compila apuntando al proxy:

```bash
fvm flutter build web --dart-define-from-file=dart_defines.json \
  --dart-define=PROXY_URL=http://localhost:8787
```

Nota: las URLs de audio de YouTube quedan ligadas a la IP de quien las pide.
Por eso el audio también pasa por el proxy y no se sirve directo al navegador.

## Endpoint `/audio`

`GET /audio?url=<lista HLS>` descarga todos los segmentos, quita sus cabeceras
ID3 y responde un único `audio/aac` con `Content-Length` y soporte de `Range`
(duración y seek en el navegador). El audio completo se guarda en memoria
(máximo 8 canciones, 10 minutos), así que cada canción consume unos MB de RAM
mientras esté en caché.
