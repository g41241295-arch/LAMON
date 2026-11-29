require('dotenv').config();
const express = require('express');
const cors = require('cors');
const {
  handleCreateTransaction,
  handleWebhook,
  handleCheckPayment,
} = require('./paymentHandler');
const {
  handleVerifyPatient,
  handleGetPatientStatus,
  handleUnlinkPatient,
  handlePostPatientRaw,
  handlePatchPatientRaw,
  handleGetPatientRaw,
} = require('./satusehatHandler');
const satuSehatService = require('./satusehatService');

const app = express();

// Konfigurasi CORS
const allowedOrigins = process.env.PAYMENT_ALLOWED_ORIGINS
  ? process.env.PAYMENT_ALLOWED_ORIGINS.split(',').map((s) => s.trim())
  : ['*'];

app.use(
  cors({
    origin: (origin, callback) => {
      if (!origin || allowedOrigins.includes('*') || allowedOrigins.includes(origin)) {
        return callback(null, true);
      }
      return callback(new Error('Origin tidak diizinkan oleh CORS'));
    },
    methods: ['GET', 'POST', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization'],
  })
);

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// Health Check
app.get('/', (req, res) => {
  res.status(200).json({
    status: 'online',
    service: 'LAMON Payment Backend (Midtrans Snap Sandbox)',
    timestamp: new Date().toISOString(),
  });
});

app.get('/health', (req, res) => {
  res.status(200).json({ status: 'ok' });
});

// Endpoint Health Check Publik dengan Verifikasi Status Lingkungan
app.get('/api/health', (req, res) => {
  const midtransKey = Boolean(
    process.env.MIDTRANS_SERVER_KEY &&
    process.env.MIDTRANS_SERVER_KEY.trim() !== '' &&
    !process.env.MIDTRANS_SERVER_KEY.includes('YOUR_SERVER_KEY')
  );

  let firebaseAdmin = false;
  const saEnv = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (saEnv && saEnv.trim() !== '' && !saEnv.includes('placeholder')) {
    try {
      const clean = saEnv.trim();
      if (clean.startsWith('{')) {
        JSON.parse(clean);
        firebaseAdmin = true;
      } else {
        const decoded = Buffer.from(clean, 'base64').toString('utf8');
        JSON.parse(decoded);
        firebaseAdmin = true;
      }
    } catch (_) {
      firebaseAdmin = false;
    }
  }

  res.status(200).json({
    ok: true,
    env: {
      midtransKey,
      firebaseAdmin,
      satusehat: satuSehatService.isConfigured(),
    },
  });
});

// Wrapper untuk menangani async route handler secara aman
const asyncHandler = (fn) => (req, res, next) => {
  Promise.resolve(fn(req, res, next)).catch(next);
};

// Routes Pembayaran
app.post('/api/create-transaction', asyncHandler(handleCreateTransaction));
app.post('/api/midtrans-webhook', asyncHandler(handleWebhook));
app.post('/api/check-payment', asyncHandler(handleCheckPayment));

// Routes Integrasi SatuSehat FHIR (Patient Resource)
app.post('/api/satusehat/verify-patient', asyncHandler(handleVerifyPatient));
app.get('/api/satusehat/patient-status/:uid', asyncHandler(handleGetPatientStatus));
app.post('/api/satusehat/unlink-patient', asyncHandler(handleUnlinkPatient));
app.post('/api/satusehat/patient', asyncHandler(handlePostPatientRaw));
app.patch('/api/satusehat/patient/:id', asyncHandler(handlePatchPatientRaw));
app.get('/api/satusehat/patient-fhir/:nik', asyncHandler(handleGetPatientRaw));

// Halaman Callback Pembayaran Selesai Midtrans (Dilihat oleh pengguna di webview/browser)
app.get('/payment-finish', (req, res) => {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.status(200).send(`
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Pembayaran Selesai - LAMON</title>
  <style>
    * { box-sizing: border-box; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      background: #F4F8FA;
      color: #1F5C7A;
      display: flex;
      align-items: center;
      justify-content: center;
      min-height: 100vh;
      margin: 0;
      padding: 18px;
    }
    .card {
      background: #ffffff;
      border-radius: 24px;
      padding: 36px 26px;
      max-width: 420px;
      width: 100%;
      text-align: center;
      box-shadow: 0 10px 30px rgba(31, 92, 122, 0.08);
      border: 1px solid #E2ECF2;
    }
    .icon {
      width: 76px;
      height: 76px;
      background: #E8F5E9;
      color: #2E7D32;
      border-radius: 50%;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: 40px;
      margin: 0 auto 20px auto;
    }
    h1 {
      font-size: 22px;
      font-weight: 700;
      margin: 0 0 10px 0;
      color: #1F5C7A;
    }
    p {
      font-size: 14px;
      line-height: 1.55;
      color: #557086;
      margin: 0 0 22px 0;
    }
    .hint {
      background: #EBF4F8;
      border-radius: 14px;
      padding: 16px;
      font-size: 13px;
      color: #1F5C7A;
      margin-bottom: 24px;
      text-align: left;
      line-height: 1.55;
      border-left: 4px solid #1F5C7A;
    }
    .btn {
      display: block;
      width: 100%;
      padding: 14px 0;
      background: #1F5C7A;
      color: #ffffff;
      border-radius: 12px;
      text-decoration: none;
      font-weight: 600;
      font-size: 14.5px;
      border: none;
      cursor: pointer;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="icon">✓</div>
    <h1>Pembayaran Selesai</h1>
    <p>Terima kasih! Transaksi Anda telah berhasil diproses oleh Midtrans.</p>
    <div class="hint">
      👉 <strong>Langkah Selanjutnya:</strong><br>
      Silakan <strong>tutup halaman browser ini</strong> dan kembali ke aplikasi <strong>LAMON</strong>, lalu tekan tombol <strong>"Pembayaran Selesai"</strong> untuk mengonfirmasi jadwal dan memulai konsultasi dengan dokter.
    </div>
    <button class="btn" onclick="window.close()">Tutup & Kembali ke Aplikasi</button>
  </div>
</body>
</html>
  `);
});

// Error handling middleware terpusat (tidak membocorkan stack trace / rahasia)
app.use((err, req, res, next) => {
  const statusCode = err.status || 500;
  const message = err.message || 'Terjadi kesalahan pada server pembayaran.';
  console.error(`[Error] ${req.method} ${req.url} (${statusCode}):`, message);

  res.status(statusCode).json({
    error: message,
    timestamp: new Date().toISOString(),
  });
});

module.exports = app;
