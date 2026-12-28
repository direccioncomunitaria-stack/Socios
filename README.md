# Binián Atid · Página de donaciones

Página de donaciones estilo Charidy para la campaña **Binián Atid** (בניין עתיד) de la Comunidad Israelita de Santa Fe.

- **Meta:** USD 30.000, duplicada x2 por padrinos → **USD 60.000**.
- **Contador en vivo:** se actualiza solo cada 20 segundos y muestra cada donación duplicada.
- **Pago único o mensual** durante la cantidad de meses que elija el donante (2 a 60). Como en Charidy, el total comprometido suma al contador desde el primer pago.
- **Mercado Pago** (en pesos, con la cotización configurada), **PayPal** (en dólares) y **transferencia bancaria** con comprobante (solo pago único). La página muestra solo los medios configurados.
- **Embajadores:** cada uno con su link (`?ref=nombre-apellido`), su meta y su recaudación.
- Dedicatorias (en honor / en memoria), mensaje, donación anónima y elección del proyecto.
- **Seis proyectos:** becas, Reshet, Shoresh, vida judía, Bialik y museo (`AREAS` y `LEVELS` en `index.html`).

## Cómo está armado

| Parte | Dónde |
|---|---|
| Página | `index.html` + `img/` → GitHub Pages |
| Base de datos | Supabase, proyecto `binian-atid` (`supabase/migrations/`) |
| Crear el pago | Edge function `create-donation` |
| Confirmación Mercado Pago | Edge function `mp-webhook` |
| Confirmación PayPal | Edge function `paypal-return` |
| Comprobantes de transferencia | Edge function `transfer-receipt` → bucket privado `receipts` |
| Panel de administración | `admin.html` (acceso: tabla `admins`) |

## Puesta en marcha (una sola vez)

1. **Credenciales de pago** → Supabase › proyecto `binian-atid` › Edge Functions › *Secrets*:
   - `MP_ACCESS_TOKEN`: Access Token de **producción** de Mercado Pago (Tus integraciones › Credenciales).
   - `PAYPAL_CLIENT_ID` y `PAYPAL_SECRET`: app *Live* en developer.paypal.com (cuenta PayPal Business).
   - `PAYPAL_ENV`: `live` (o `sandbox` para probar).
2. **Webhook de Mercado Pago** → Tus integraciones › Webhooks: URL
   `https://mwgcihrwmezqhcnhmimc.supabase.co/functions/v1/mp-webhook`, eventos *Pagos* y *Planes y suscripciones*.
3. **Ingreso al panel** → Supabase › Authentication › URL Configuration: *Site URL*
   `https://direccioncomunitaria-stack.github.io/Socios/admin.html`, y agregar esa misma dirección en *Redirect URLs*.
   Sin esto, el enlace que llega por mail lleva a `localhost`. La primera vez se entra con el enlace; adentro, *Cambiar contraseña*.
4. **GitHub Pages** → Settings › Pages › Source: *GitHub Actions*. Al hacer merge a `main`, la página se publica en
   `https://direccioncomunitaria-stack.github.io/Socios/` (si cambia la URL, actualizar `site_url` en `campaign_settings`).

## Administrar la campaña (`admin.html`)

- **Donaciones:** ver todas, abrir comprobantes y confirmar o rechazar transferencias. Al confirmar se puede corregir el monto
  realmente recibido; recién ahí la donación suma al contador.
- **Embajadores:** agregar, copiar el link, ocultar.
- **Configuración:** cotización, primer y último día de campaña, contacto del pie y cuentas bancarias en pesos y dólares.

El primer día es opcional: vacío, se puede donar desde ya. Si se carga, antes de esa fecha la página muestra la cuenta regresiva y no deja donar. Para probar los pagos antes, abrirla con `?prueba=1`.

Desde Supabase › Table editor:

- `campaign_settings`: meta (`goal_usd`) y multiplicador (`match_multiplier`).
- `donations`: para cargar una donación en **efectivo**, agregar una fila con `provider = offline`, `status = approved`,
  `approved_at = now()`, `name`, `amount_usd` y `months`. Para sacar una donación del contador, cambiar `status` a `cancelled`.

Textos y montos siguen la campaña en Charidy; las imágenes salen de ahí y del *Binian-Atid-Dossier-2026*.
