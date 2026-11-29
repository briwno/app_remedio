const path = require('path');
require('dotenv').config({ path: path.resolve(__dirname, '../.env') });

const express = require('express');
const cors = require('cors');
const { Pool } = require('pg');
const webPush = require('web-push');

const PORT = Number(process.env.PORT || 3000);
const DATABASE_URL = process.env.DATABASE_URL;
const CORS_ORIGIN = process.env.CORS_ORIGIN || '*';
const VAPID_PUBLIC_KEY = process.env.VAPID_PUBLIC_KEY || '';
const VAPID_PRIVATE_KEY = process.env.VAPID_PRIVATE_KEY || '';
const VAPID_SUBJECT = process.env.VAPID_SUBJECT || 'mailto:contato@exemplo.com';

if (!DATABASE_URL) {
  console.error('Erro: DATABASE_URL não definida no .env.');
  process.exit(1);
}

const pool = new Pool({
  connectionString: DATABASE_URL,
  ssl: { rejectUnauthorized: false },
});

const webPushEnabled = Boolean(VAPID_PUBLIC_KEY && VAPID_PRIVATE_KEY);
if (webPushEnabled) {
  webPush.setVapidDetails(VAPID_SUBJECT, VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY);
} else {
  console.warn('Aviso: VAPID_PUBLIC_KEY/VAPID_PRIVATE_KEY não configuradas; envio de Web Push desativado.');
}

async function initDatabase() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS remedios (
      id TEXT PRIMARY KEY,
      nome TEXT NOT NULL,
      dosagem TEXT,
      horarios JSONB NOT NULL DEFAULT '[]',
      diario BOOLEAN NOT NULL DEFAULT true,
      ativo BOOLEAN NOT NULL DEFAULT true
    )
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS registros (
      id SERIAL PRIMARY KEY,
      remedio_id TEXT NOT NULL,
      data_hora TIMESTAMPTZ NOT NULL,
      horario_previsto TEXT,
      UNIQUE(remedio_id, data_hora)
    )
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS notification_settings (
      id INTEGER PRIMARY KEY DEFAULT 1,
      lembrete_antes BOOLEAN DEFAULT true,
      minutos_antes INTEGER DEFAULT 10,
      lembrete_na_hora BOOLEAN DEFAULT true,
      lembrete_depois BOOLEAN DEFAULT true,
      minutos_depois INTEGER DEFAULT 30
    )
  `);

  await pool.query(`
    INSERT INTO notification_settings (id)
    VALUES (1)
    ON CONFLICT (id) DO NOTHING
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS mensagem_do_dia (
      id INTEGER PRIMARY KEY DEFAULT 1,
      mensagem TEXT NOT NULL DEFAULT 'Cuide-se bem, Nanay! 💜'
    )
  `);

  await pool.query(`
    INSERT INTO mensagem_do_dia (id, mensagem)
    VALUES (1, 'Cuide-se bem, Nanay! 💜')
    ON CONFLICT (id) DO NOTHING
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS push_subscriptions (
      endpoint TEXT PRIMARY KEY,
      subscription JSONB NOT NULL,
      timezone TEXT NOT NULL DEFAULT 'America/Sao_Paulo',
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);
}

const app = express();
app.use(cors({ origin: CORS_ORIGIN === '*' ? true : CORS_ORIGIN.split(',') }));
app.use(express.json());

let initPromise = null;
function ensureInitialized() {
  if (!initPromise) {
    initPromise = initDatabase().catch((err) => {
      initPromise = null;
      throw err;
    });
  }
  return initPromise;
}

app.use(async (_req, res, next) => {
  try {
    await ensureInitialized();
    next();
  } catch (err) {
    res.status(500).json({ error: 'Falha ao inicializar banco: ' + err.message });
  }
});

app.get('/api/health', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ ok: true, webPushEnabled });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

app.get('/api/mensagem-do-dia', async (_req, res) => {
  try {
    const { rows } = await pool.query('SELECT mensagem FROM mensagem_do_dia WHERE id = 1');
    res.json({ mensagem: rows[0]?.mensagem ?? 'Cuide-se bem, Nanay! 💜' });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/api/mensagem-do-dia', async (req, res) => {
  try {
    const mensagem = String(req.body?.mensagem ?? '').trim();
    if (!mensagem) {
      return res.status(400).json({ error: 'Campo "mensagem" é obrigatório.' });
    }
    await pool.query(
      `INSERT INTO mensagem_do_dia (id, mensagem)
       VALUES (1, $1)
       ON CONFLICT (id) DO UPDATE SET mensagem = EXCLUDED.mensagem`,
      [mensagem]
    );
    res.json({ ok: true, mensagem });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/remedios', async (_req, res) => {
  try {
    const { rows } = await pool.query('SELECT id, nome, dosagem, horarios, diario, ativo FROM remedios ORDER BY nome');
    res.json(rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/api/remedios/:id', async (req, res) => {
  const { id } = req.params;
  const { nome, dosagem = null, horarios = [], diario = true, ativo = true } = req.body;
  try {
    await pool.query(
      `INSERT INTO remedios (id, nome, dosagem, horarios, diario, ativo)
       VALUES ($1, $2, $3, $4::jsonb, $5, $6)
       ON CONFLICT (id) DO UPDATE SET
         nome = EXCLUDED.nome,
         dosagem = EXCLUDED.dosagem,
         horarios = EXCLUDED.horarios,
         diario = EXCLUDED.diario,
         ativo = EXCLUDED.ativo`,
      [id, nome, dosagem, JSON.stringify(horarios), Boolean(diario), Boolean(ativo)]
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/api/remedios/:id', async (req, res) => {
  const { id } = req.params;
  try {
    await pool.query('DELETE FROM registros WHERE remedio_id = $1', [id]);
    await pool.query('DELETE FROM remedios WHERE id = $1', [id]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/registros', async (_req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT remedio_id AS "remedioId", data_hora AS "dataHora", horario_previsto AS "horarioPrevisto" FROM registros ORDER BY data_hora DESC'
    );
    res.json(rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/api/registros', async (req, res) => {
  const { remedioId, dataHora, horarioPrevisto = null } = req.body;
  try {
    await pool.query(
      `INSERT INTO registros (remedio_id, data_hora, horario_previsto)
       VALUES ($1, $2, $3)
       ON CONFLICT DO NOTHING`,
      [remedioId, dataHora, horarioPrevisto]
    );
    res.status(201).json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/api/registros', async (req, res) => {
  const { remedioId, data, horarioPrevisto } = req.query;
  if (!remedioId || !data) {
    return res.status(400).json({ error: 'remedioId e data são obrigatórios' });
  }
  try {
    const diaInicio = new Date(`${data}T00:00:00`);
    const diaFim = new Date(diaInicio.getTime() + 24 * 60 * 60 * 1000);
    if (horarioPrevisto !== undefined) {
      await pool.query(
        `DELETE FROM registros
         WHERE remedio_id = $1 AND data_hora >= $2 AND data_hora < $3 AND horario_previsto = $4`,
        [remedioId, diaInicio.toISOString(), diaFim.toISOString(), horarioPrevisto]
      );
    } else {
      await pool.query(
        `DELETE FROM registros
         WHERE remedio_id = $1 AND data_hora >= $2 AND data_hora < $3 AND horario_previsto IS NULL`,
        [remedioId, diaInicio.toISOString(), diaFim.toISOString()]
      );
    }
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/api/registros/especifico', async (req, res) => {
  const { remedioId, dataHora } = req.query;
  if (!remedioId || !dataHora) {
    return res.status(400).json({ error: 'remedioId e dataHora são obrigatórios' });
  }
  try {
    await pool.query(
      'DELETE FROM registros WHERE remedio_id = $1 AND data_hora = $2',
      [remedioId, dataHora]
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/notification-settings', async (_req, res) => {
  try {
    const { rows } = await pool.query('SELECT * FROM notification_settings WHERE id = 1');
    const row = rows[0];
    res.json({
      lembreteAntes: row?.lembrete_antes ?? true,
      minutosAntes: row?.minutos_antes ?? 10,
      lembreteNaHora: row?.lembrete_na_hora ?? true,
      lembreteDepois: row?.lembrete_depois ?? true,
      minutosDepois: row?.minutos_depois ?? 30,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/api/notification-settings', async (req, res) => {
  const {
    lembreteAntes = true,
    minutosAntes = 10,
    lembreteNaHora = true,
    lembreteDepois = true,
    minutosDepois = 30,
  } = req.body;
  try {
    await pool.query(
      `INSERT INTO notification_settings
         (id, lembrete_antes, minutos_antes, lembrete_na_hora, lembrete_depois, minutos_depois)
       VALUES (1, $1, $2, $3, $4, $5)
       ON CONFLICT (id) DO UPDATE SET
         lembrete_antes = EXCLUDED.lembrete_antes,
         minutos_antes = EXCLUDED.minutos_antes,
         lembrete_na_hora = EXCLUDED.lembrete_na_hora,
         lembrete_depois = EXCLUDED.lembrete_depois,
         minutos_depois = EXCLUDED.minutos_depois`,
      [
        Boolean(lembreteAntes),
        Number(minutosAntes),
        Boolean(lembreteNaHora),
        Boolean(lembreteDepois),
        Number(minutosDepois),
      ]
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/api/push/subscribe', async (req, res) => {
  const { subscription, timezone = 'America/Sao_Paulo' } = req.body;
  if (!subscription?.endpoint) {
    return res.status(400).json({ error: 'subscription.endpoint é obrigatório' });
  }
  try {
    await pool.query(
      `INSERT INTO push_subscriptions (endpoint, subscription, timezone, updated_at)
       VALUES ($1, $2::jsonb, $3, NOW())
       ON CONFLICT (endpoint) DO UPDATE SET
         subscription = EXCLUDED.subscription,
         timezone = EXCLUDED.timezone,
         updated_at = NOW()`,
      [subscription.endpoint, JSON.stringify(subscription), timezone]
    );
    res.status(201).json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/api/push/unsubscribe', async (req, res) => {
  const { endpoint } = req.body;
  if (!endpoint) {
    return res.status(400).json({ error: 'endpoint é obrigatório' });
  }
  try {
    await pool.query('DELETE FROM push_subscriptions WHERE endpoint = $1', [endpoint]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

function getLocalDateAndMinutes(date, timeZone) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(date);

  const map = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  const dateStr = `${map.year}-${map.month}-${map.day}`;
  const minutes = Number(map.hour) * 60 + Number(map.minute);
  return { dateStr, minutes };
}

const sentCache = new Set();

async function runPushSchedulerTick() {
  if (!webPushEnabled) return;
  try {
    const [{ rows: subs }, { rows: meds }, { rows: settingsRows }, { rows: regs }] =
      await Promise.all([
        pool.query('SELECT endpoint, subscription, timezone FROM push_subscriptions'),
        pool.query('SELECT id, nome, dosagem, horarios FROM remedios WHERE diario = true AND ativo = true'),
        pool.query('SELECT * FROM notification_settings WHERE id = 1'),
        pool.query("SELECT remedio_id, data_hora, horario_previsto FROM registros WHERE data_hora >= NOW() - INTERVAL '2 days'"),
      ]);

    if (subs.length === 0 || meds.length === 0) return;

    const settings = settingsRows[0] || {
      lembrete_antes: true,
      minutos_antes: 10,
      lembrete_na_hora: true,
      lembrete_depois: true,
      minutos_depois: 30,
    };

    const now = new Date();

    for (const sub of subs) {
      const { dateStr, minutes } = getLocalDateAndMinutes(now, sub.timezone);

      for (const med of meds) {
        const horarios = Array.isArray(med.horarios) ? med.horarios : [];
        for (const horario of horarios) {
          const [h, m] = horario.split(':').map(Number);
          const baseMin = h * 60 + m;

          const tomouHoje = regs.some((r) => {
            if (r.remedio_id !== med.id || r.horario_previsto !== horario) return false;
            return getLocalDateAndMinutes(new Date(r.data_hora), sub.timezone).dateStr === dateStr;
          });

          const candidatos = [];
          if (settings.lembrete_antes) {
            candidatos.push({
              tipo: 'antes',
              targetMin: (baseMin - settings.minutos_antes + 1440) % 1440,
              title: `⏰ Nanay, ${med.nome} em breve!`,
              body: `Em ${settings.minutos_antes} minutos é hora de tomar ${med.nome} 💜`,
            });
          }
          if (settings.lembrete_na_hora) {
            candidatos.push({
              tipo: 'hora',
              targetMin: baseMin,
              title: `💊 Nanay, hora do ${med.nome}!`,
              body: `Tome seu ${med.nome} agora${med.dosagem ? ` - ${med.dosagem}` : ''} 💜`,
            });
          }
          if (settings.lembrete_depois && !tomouHoje) {
            candidatos.push({
              tipo: 'depois',
              targetMin: (baseMin + settings.minutos_depois) % 1440,
              title: `⚠️ Nanay, esqueceu o ${med.nome}?`,
              body: `Já faz ${settings.minutos_depois} minutos do horário de ${med.nome}. 💜`,
            });
          }

          for (const item of candidatos) {
            if (item.targetMin !== minutes) continue;
            const key = `${sub.endpoint}|${dateStr}|${med.id}|${horario}|${item.tipo}`;
            if (sentCache.has(key)) continue;
            sentCache.add(key);

            try {
              await webPush.sendNotification(
                sub.subscription,
                JSON.stringify({ title: item.title, body: item.body, url: './' })
              );
            } catch (err) {
              if (err.statusCode === 404 || err.statusCode === 410) {
                await pool.query('DELETE FROM push_subscriptions WHERE endpoint = $1', [sub.endpoint]);
              } else {
                console.error('Erro ao enviar Web Push:', err.message);
              }
            }
          }
        }
      }
    }
  } catch (err) {
    console.error('Erro no agendador Web Push:', err.message);
  }
}

app.get('/api/cron/push', async (_req, res) => {
  await runPushSchedulerTick();
  res.json({ ok: true });
});

if (require.main === module) {
  ensureInitialized()
    .then(() => {
      app.listen(PORT, () => {
        console.log(`API Remédios da Nanay rodando na porta ${PORT}`);
      });
      setInterval(runPushSchedulerTick, 60 * 1000);
    })
    .catch((err) => {
      console.error('Falha ao inicializar banco:', err);
      process.exit(1);
    });
}

module.exports = app;
