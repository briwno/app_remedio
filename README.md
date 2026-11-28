# Remédios da Nanay 💊

Aplicativo **Flutter** multiplataforma (Android nativo + Web/PWA instalável no Safari do iPhone) para controle diário de remédios, histórico e lembretes.

## Arquitetura

- **Android nativo**: mantém notificações locais agendadas com `flutter_local_notifications` (`AlarmManager` exato), verificação de permissões nativas e auto-atualização por APK via GitHub Releases.
- **Web / PWA (iPhone Safari e Desktop)**:
  - Sem dependências incompatíveis com navegador (`dart:io`, `postgres`, `open_filex`, `.env` no bundle).
  - Serviços separados por **imports condicionais** em `lib/services/`.
  - Persistência via interface `RemedioRepository` (`lib/repositories/`) com `HttpRemedioRepository` (API HTTP) e fallback automático local com `shared_preferences`.
  - Lembretes em segundo plano no Web utilizam **Web Push** (`web/push-sw.js` + `web/web_push_interop.js`) agendado pelo backend (`backend/server.js`), pois navegadores não suportam alarmes locais exatos com o PWA fechado.

## Desenvolvimento Local

### 1. App Flutter (modo local com `shared_preferences`)

```bash
flutter pub get
flutter run -d chrome
```

### 2. App Flutter conectado ao Backend HTTP + Web Push

1. Configure o arquivo `.env` na raiz (usado **apenas pelo backend**, nunca empacotado no Flutter Web):
   ```env
   DATABASE_URL=postgresql://...
   PORT=3000
   CORS_ORIGIN=*
   VAPID_PUBLIC_KEY=...
   VAPID_PRIVATE_KEY=...
   VAPID_SUBJECT=mailto:seu-email@exemplo.com
   ```
   Para gerar chaves VAPID:
   ```bash
   npx web-push generate-vapid-keys
   ```
2. Suba o backend:
   ```bash
   cd backend
   npm install
   npm start
   ```
3. Rode o Flutter Web passando a URL da API e a chave pública VAPID via `--dart-define`:
   ```bash
   flutter run -d chrome ^
     --dart-define=API_BASE_URL=http://localhost:3000 ^
     --dart-define=WEB_PUSH_VAPID_PUBLIC_KEY=SUA_VAPID_PUBLIC_KEY
   ```

## Build Web (PWA) e Deploy Estático

```bash
flutter build web --release ^
  --dart-define=API_BASE_URL=https://sua-api.exemplo.com ^
  --dart-define=WEB_PUSH_VAPID_PUBLIC_KEY=SUA_VAPID_PUBLIC_KEY
```

O resultado será gerado em `build/web`. Publique o conteúdo de `build/web` em qualquer hospedagem estática com **HTTPS** obrigatório (Vercel, Netlify, Cloudflare Pages, Firebase Hosting ou Nginx com TLS).

> **Importante:** HTTPS é obrigatório para Service Workers, instalação como PWA e Web Push no Safari do iPhone.

## Como Instalar no iPhone (Safari)

1. Abra a URL HTTPS do PWA no **Safari** do iPhone.
2. Toque no botão **Compartilhar** (ícone de quadrado com seta para cima).
3. Selecione **Adicionar à Tela de Início** e confirme.
4. Abra o app pelo ícone criado na Tela de Início (modo `standalone`).
5. Em **Ajustes** dentro do app, ative **Web Push (PWA)** para receber lembretes com o app fechado (requer iOS 16.4+ e backend configurado).

## Endpoints HTTP do Backend

| Método | Rota | Descrição |
| --- | --- | --- |
| `GET` | `/api/health` | Verifica saúde da API e conexão com o banco |
| `GET` | `/api/mensagem-do-dia` | Retorna `{ "mensagem": "..." }` |
| `GET` | `/api/remedios` | Lista todos os remédios |
| `PUT` | `/api/remedios/:id` | Cria ou atualiza um remédio |
| `DELETE` | `/api/remedios/:id` | Remove um remédio e seus registros |
| `GET` | `/api/registros` | Lista registros de doses tomadas |
| `POST` | `/api/registros` | Registra uma dose tomada |
| `DELETE` | `/api/registros?remedioId=...&data=YYYY-MM-DD&horarioPrevisto=...` | Remove registro por dia/horário |
| `DELETE` | `/api/registros/especifico?remedioId=...&dataHora=...` | Remove um registro específico |
| `GET` | `/api/notification-settings` | Retorna preferências de lembretes |
| `PUT` | `/api/notification-settings` | Atualiza preferências de lembretes |
| `POST` | `/api/push/subscribe` | Salva assinatura Web Push e fuso horário |
| `POST` | `/api/push/unsubscribe` | Remove assinatura Web Push |

## Qualidade e Testes

```bash
flutter analyze
flutter test
flutter build web --release
```
