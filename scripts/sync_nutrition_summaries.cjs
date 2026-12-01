const path = require('path');
const os = require('os');
const https = require('https');

const firebaseToolsAuthPath = path.join(
  process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'),
  'npm',
  'node_modules',
  'firebase-tools',
  'lib',
  'auth',
);

const auth = require(firebaseToolsAuthPath);

const PROJECT_ID = 'lamon-a720b';
const BASE_URL = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

const MONTHS_ID = [
  '',
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

function isValidDateString(dateStr) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr || '')) return false;
  const [y, m, d] = dateStr.split('-').map(Number);
  const dt = new Date(y, m - 1, d);
  return dt.getFullYear() === y && dt.getMonth() === m - 1 && dt.getDate() === d;
}

function formatDateLabel(dateStr) {
  if (!isValidDateString(dateStr)) return dateStr || '-';
  const [y, m, d] = dateStr.split('-').map(Number);
  return `${d} ${MONTHS_ID[m]} ${y}`;
}

function fromFirestoreValue(val) {
  if (!val || typeof val !== 'object') return null;
  if ('stringValue' in val) return val.stringValue;
  if ('integerValue' in val) return Number(val.integerValue);
  if ('doubleValue' in val) return Number(val.doubleValue);
  if ('booleanValue' in val) return Boolean(val.booleanValue);
  if ('nullValue' in val) return null;
  if ('timestampValue' in val) return val.timestampValue;
  if ('arrayValue' in val) {
    return (val.arrayValue.values || []).map(fromFirestoreValue);
  }
  if ('mapValue' in val) {
    const out = {};
    const fields = val.mapValue.fields || {};
    for (const [k, v] of Object.entries(fields)) {
      out[k] = fromFirestoreValue(v);
    }
    return out;
  }
  return null;
}

function toFirestoreValue(val, forceDouble = false) {
  if (val === null || val === undefined) return { nullValue: null };
  if (typeof val === 'boolean') return { booleanValue: val };
  if (typeof val === 'number') {
    if (!forceDouble && Number.isInteger(val)) {
      return { integerValue: String(val) };
    }
    return { doubleValue: val };
  }
  if (typeof val === 'string') return { stringValue: val };
  if (val instanceof Date) return { timestampValue: val.toISOString() };
  if (Array.isArray(val)) {
    return { arrayValue: { values: val.map((item) => toFirestoreValue(item)) } };
  }
  if (typeof val === 'object') {
    const fields = {};
    for (const [k, v] of Object.entries(val)) {
      if (v !== undefined) {
        fields[k] = toFirestoreValue(v);
      }
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(val) };
}

function getKarboNutrition(raw) {
  const lower = String(raw || '').trim().toLowerCase();
  if (lower.includes('putih')) return { calories: 204, protein: 4.2, carbs: 44.1, fat: 0.4 };
  if (lower.includes('merah')) return { calories: 165, protein: 3.5, carbs: 35.0, fat: 1.5 };
  if (lower.includes('roti')) return { calories: 160, protein: 5.5, carbs: 30.0, fat: 2.0 };
  if (lower.includes('mie')) return { calories: 220, protein: 5.0, carbs: 42.0, fat: 3.5 };
  if (lower.includes('kentang')) return { calories: 130, protein: 2.8, carbs: 30.0, fat: 0.2 };
  return { calories: 180, protein: 4.0, carbs: 38.0, fat: 1.0 };
}

function getProteinNutrition(raw) {
  const lower = String(raw || '').trim().toLowerCase();
  if (lower.includes('ayam')) return { calories: 195, protein: 25.0, carbs: 0.0, fat: 9.0 };
  if (lower.includes('sapi')) return { calories: 250, protein: 26.0, carbs: 0.0, fat: 15.0 };
  if (lower.includes('ikan')) return { calories: 140, protein: 22.0, carbs: 0.0, fat: 5.0 };
  if (lower.includes('telur')) return { calories: 78, protein: 6.5, carbs: 0.6, fat: 5.3 };
  if (lower.includes('tahu') || lower.includes('tempe')) {
    return { calories: 150, protein: 14.0, carbs: 7.0, fat: 7.5 };
  }
  if (lower.includes('udang') || lower.includes('cumi')) {
    return { calories: 110, protein: 20.0, carbs: 0.5, fat: 1.5 };
  }
  return { calories: 160, protein: 18.0, carbs: 2.0, fat: 8.0 };
}

function getSayuranNutrition(raw) {
  const lower = String(raw || '').trim().toLowerCase();
  if (lower.includes('bayam')) return { calories: 23, protein: 2.9, carbs: 3.6, fat: 0.4 };
  if (lower.includes('kembang kol') || lower.includes('kol')) {
    return { calories: 25, protein: 2.0, carbs: 5.0, fat: 0.3 };
  }
  if (lower.includes('sawi')) return { calories: 20, protein: 1.8, carbs: 3.2, fat: 0.2 };
  if (lower.includes('brokoli')) return { calories: 34, protein: 2.8, carbs: 6.6, fat: 0.4 };
  if (lower.includes('wortel')) return { calories: 41, protein: 0.9, carbs: 9.6, fat: 0.2 };
  if (lower.includes('kangkung')) return { calories: 19, protein: 2.6, carbs: 3.1, fat: 0.2 };
  return { calories: 25, protein: 2.0, carbs: 4.0, fat: 0.3 };
}

function calculateSummary(userId, userEmail, tanggal, entries) {
  // 1. jenisMakananStats
  let totalJenis = 0;
  let junkCount = 0;
  let homeCount = 0;
  for (const e of entries) {
    for (const j of e.jenis_makanan || []) {
      const clean = String(j).trim().toLowerCase();
      if (clean === 'junk food') {
        junkCount++;
        totalJenis++;
      } else if (clean === 'homemade') {
        homeCount++;
        totalJenis++;
      }
    }
  }
  const jenisMakananPercentage =
    totalJenis === 0
      ? { 'Junk Food': 0, Homemade: 0 }
      : {
          'Junk Food': Math.round((junkCount / totalJenis) * 100),
          Homemade: Math.round((homeCount / totalJenis) * 100),
        };

  // 2. proteinStats
  const proteinCounts = {};
  let totalProt = 0;
  for (const e of entries) {
    for (const p of e.protein || []) {
      let name = String(p).trim();
      if (
        name.toLowerCase() === 'lainnya' &&
        e.protein_lainnya &&
        String(e.protein_lainnya).trim().length > 0
      ) {
        name = String(e.protein_lainnya).trim();
      }
      if (name.length > 0) {
        proteinCounts[name] = (proteinCounts[name] || 0) + 1;
        totalProt++;
      }
    }
  }
  const proteinEntries =
    totalProt === 0
      ? []
      : Object.entries(proteinCounts)
          .map(([k, v]) => [k, Math.round((v / totalProt) * 100)])
          .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const proteinSourcePercentage = Object.fromEntries(proteinEntries);

  // 3. rasaDominanStats
  const dominantCounts = { Pedas: 0, Asin: 0, Asam: 0, Manis: 0, Berlemak: 0 };
  let countedRasa = 0;
  for (const e of entries) {
    const tastes = {
      Pedas: Number(e.level_pedas || 0),
      Asin: Number(e.level_asin || 0),
      Asam: Number(e.level_asam || 0),
      Manis: Number(e.level_manis || 0),
      Berlemak: Number(e.level_berlemak || 0),
    };
    const maxVal = Math.max(...Object.values(tastes));
    if (maxVal === 0) continue;
    countedRasa++;
    for (const [k, v] of Object.entries(tastes)) {
      if (v === maxVal) dominantCounts[k]++;
    }
  }
  const rasaEntries =
    countedRasa === 0
      ? []
      : Object.entries(dominantCounts)
          .filter(([, v]) => v > 0)
          .map(([k, v]) => [k, Math.round((v / countedRasa) * 100)])
          .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const rasaDominanPercentage = Object.fromEntries(rasaEntries);

  // 4. minumanStats
  let kopi = 0;
  let soda = 0;
  let lainnya = 0;
  for (const e of entries) {
    if (e.konsumsi_kopi) kopi++;
    if (e.konsumsi_soda) soda++;
    if (!e.konsumsi_kopi && !e.konsumsi_soda) lainnya++;
  }
  const totalMinuman = kopi + soda + lainnya;
  const minumanPercentage =
    totalMinuman === 0
      ? { Kopi: 0, Soda: 0, Lainnya: 0 }
      : {
          Kopi: Math.round((kopi / totalMinuman) * 100),
          Soda: Math.round((soda / totalMinuman) * 100),
          Lainnya: Math.round((lainnya / totalMinuman) * 100),
        };

  // 5. bebanHarian
  const malamEntries = entries.filter((e) => e.sesi === 'makan_malam');
  let bebanPikiran = { percentage: 0, average: 0.0, hasData: false };
  let bebanAktivitas = { percentage: 0, average: 0.0, hasData: false };
  if (malamEntries.length > 0) {
    let totalPikiran = 0;
    let totalAktivitas = 0;
    for (const e of malamEntries) {
      totalPikiran += Number(e.beban_pikiran || 0) + 1;
      totalAktivitas += Number(e.beban_aktivitas || 0) + 1;
    }
    const avgPikiran = totalPikiran / malamEntries.length;
    const avgAktivitas = totalAktivitas / malamEntries.length;
    bebanPikiran = {
      percentage: Math.round((avgPikiran / 5.0) * 100),
      average: Number(avgPikiran.toFixed(1)),
      hasData: true,
    };
    bebanAktivitas = {
      percentage: Math.round((avgAktivitas / 5.0) * 100),
      average: Number(avgAktivitas.toFixed(1)),
      hasData: true,
    };
  }

  // 6. lambungRisk
  let score = 0.0;
  const triggers = [];
  const junkPct = jenisMakananPercentage['Junk Food'] || 0;
  if (junkPct >= 50) {
    score += 3.0;
    triggers.push(`junk food tinggi (${junkPct}%)`);
  } else if (junkPct > 0) {
    score += 1.5;
    triggers.push(`konsumsi junk food (${junkPct}%)`);
  }

  const dominantKeys = new Set(rasaEntries.map(([k]) => k.toLowerCase()));

  if (dominantKeys.has('pedas')) {
    score += 3.0;
    triggers.push('rasa dominan pedas');
  } else if (entries.some((e) => Number(e.level_pedas || 0) >= 3)) {
    score += 2.0;
    triggers.push('makanan pedas');
  } else if (entries.some((e) => Number(e.level_pedas || 0) === 2)) {
    score += 1.0;
  }

  if (dominantKeys.has('asam')) {
    score += 2.5;
    triggers.push('rasa dominan asam');
  } else if (entries.some((e) => Number(e.level_asam || 0) >= 3)) {
    score += 2.0;
    triggers.push('makanan asam');
  } else if (entries.some((e) => Number(e.level_asam || 0) === 2)) {
    score += 1.0;
  }

  if (dominantKeys.has('berlemak')) {
    score += 2.5;
    triggers.push('makanan dominan berlemak');
  } else if (entries.some((e) => Number(e.level_berlemak || 0) >= 3)) {
    score += 2.0;
    triggers.push('makanan berlemak tinggi');
  } else if (entries.some((e) => Number(e.level_berlemak || 0) === 2)) {
    score += 1.0;
  }

  if (dominantKeys.has('asin')) {
    score += 1.5;
    triggers.push('rasa dominan asin');
  } else if (entries.some((e) => Number(e.level_asin || 0) >= 3)) {
    score += 1.0;
    triggers.push('makanan tinggi garam/asin');
  } else if (entries.some((e) => Number(e.level_asin || 0) === 2)) {
    score += 0.5;
  }

  const kopiPct = minumanPercentage.Kopi || 0;
  const sodaPct = minumanPercentage.Soda || 0;
  if (sodaPct > 0) {
    score += sodaPct >= 30 ? 2.5 : 1.5;
    triggers.push('minuman soda');
  }
  if (kopiPct > 0) {
    score += kopiPct >= 30 ? 2.0 : 1.0;
    triggers.push('konsumsi kopi');
  }

  if (bebanPikiran.hasData) {
    if (bebanPikiran.average >= 3.5) {
      score += 2.5;
      triggers.push('beban pikiran/stres tinggi');
    } else if (bebanPikiran.average >= 2.5) {
      score += 1.0;
      triggers.push('beban pikiran cukup tinggi');
    }
  }
  if (bebanAktivitas.hasData && bebanAktivitas.average >= 4.0) {
    score += 1.0;
    triggers.push('aktivitas fisik berat');
  }
  if (entries.some((e) => Boolean(e.berbaring_setelah_makan))) {
    score += 2.0;
    triggers.push('kebiasaan berbaring setelah makan');
  }

  let level = 'aman';
  let label = 'Aman untuk Lambung';
  let explanation = '';
  if (score >= 7.0) {
    level = 'berisiko';
    label = 'Berisiko bagi Lambung';
    explanation =
      triggers.length > 0
        ? `Pola makan hari ini memiliki banyak faktor pemicu asam lambung, terutama ${triggers.join(', ')}. Hindari kombinasi ini untuk mencegah kekambuhan maag atau GERD.`
        : 'Pola makan hari ini berisiko memperburuk kondisi lambung. Disarankan segera kurangi konsumsi makanan pemicu.';
  } else if (score >= 3.5) {
    level = 'perluDiperhatikan';
    label = 'Perlu Diperhatikan';
    explanation =
      triggers.length > 0
        ? `Pola makan hari ini didominasi beberapa pemicu seperti ${triggers.join(', ')}. Disarankan kurangi untuk menjaga lambung tetap stabil.`
        : 'Terdapat beberapa indikator pola makan yang perlu diperhatikan agar tidak membebani kerja lambung.';
  } else {
    level = 'aman';
    label = 'Aman untuk Lambung';
    explanation =
      jenisMakananPercentage.Homemade === 100
        ? 'Pola makan hari ini didominasi makanan homemade yang ramah lambung tanpa pemicu asam lambung berlebih. Pertahankan pola sehat ini!'
        : 'Pola makan hari ini relatif ramah lambung dan rendah makanan pemicu refluks. Lambung Anda aman.';
  }

  // 7. asupanNutrisi
  let totalCalories = 0;
  let totalProtein = 0.0;
  let totalCarbs = 0.0;
  let totalFat = 0.0;
  for (const e of entries) {
    for (const k of e.sumber_karbohidrat || []) {
      const nut = getKarboNutrition(k);
      totalCalories += nut.calories;
      totalProtein += nut.protein;
      totalCarbs += nut.carbs;
      totalFat += nut.fat;
    }
    for (const p of e.protein || []) {
      let pName = String(p);
      if (
        pName.trim().toLowerCase() === 'lainnya' &&
        e.protein_lainnya &&
        String(e.protein_lainnya).trim().length > 0
      ) {
        pName = String(e.protein_lainnya).trim();
      }
      const nut = getProteinNutrition(pName);
      totalCalories += nut.calories;
      totalProtein += nut.protein;
      totalCarbs += nut.carbs;
      totalFat += nut.fat;
    }
    for (const s of e.sayuran || []) {
      let sName = String(s);
      if (
        sName.trim().toLowerCase() === 'lainnya' &&
        e.sayuran_lainnya &&
        String(e.sayuran_lainnya).trim().length > 0
      ) {
        sName = String(e.sayuran_lainnya).trim();
      }
      const nut = getSayuranNutrition(sName);
      totalCalories += nut.calories;
      totalProtein += nut.protein;
      totalCarbs += nut.carbs;
      totalFat += nut.fat;
    }
    for (const j of e.jenis_makanan || []) {
      if (String(j).trim().toLowerCase() === 'junk food') {
        totalCalories += 180;
        totalProtein += 3.0;
        totalCarbs += 15.0;
        totalFat += 12.0;
      }
    }
    switch (Number(e.level_berlemak || 0)) {
      case 1:
        totalFat += 2.0;
        totalCalories += 18;
        break;
      case 2:
        totalFat += 5.0;
        totalCalories += 45;
        break;
      case 3:
        totalFat += 9.0;
        totalCalories += 81;
        break;
      case 4:
        totalFat += 14.0;
        totalCalories += 126;
        break;
    }
    if (e.konsumsi_soda) {
      totalCalories += 140;
      totalCarbs += 35.0;
    }
    if (e.konsumsi_kopi) {
      totalCalories += 25;
      totalProtein += 0.5;
      totalCarbs += 4.0;
      totalFat += 0.5;
    }
  }

  const sessionOrder = { sarapan: 0, makan_siang: 1, makan_malam: 2 };
  const completedSessions = [...new Set(entries.map((e) => e.sesi || 'sarapan'))].sort(
    (a, b) => (sessionOrder[a] ?? 99) - (sessionOrder[b] ?? 99),
  );
  const entryIds = [...new Set(entries.map((e) => e._docId).filter(Boolean))].sort();

  const doc = {
    id: `${userId}_${tanggal}`,
    userId,
    tanggal,
    dateLabel: formatDateLabel(tanggal),
    totalEntries: entries.length,
    completedSessions,
    isComplete: completedSessions.length >= 3,
    entryIds,
    lambungRisk: {
      level,
      label,
      score: Number(score.toFixed(2)),
      explanation,
      triggerFactors: triggers,
    },
    asupanNutrisi: {
      calories: totalCalories,
      caloriesTarget: 2000,
      caloriesPercentage: Math.round((totalCalories / 2000) * 100),
      protein: Number(totalProtein.toFixed(1)),
      proteinTarget: 60.0,
      proteinPercentage: Math.round((totalProtein / 60.0) * 100),
      carbs: Number(totalCarbs.toFixed(1)),
      carbsTarget: 300.0,
      carbsPercentage: Math.round((totalCarbs / 300.0) * 100),
      fat: Number(totalFat.toFixed(1)),
      fatTarget: 65.0,
      fatPercentage: Math.round((totalFat / 65.0) * 100),
    },
    jenisMakananPercentage,
    proteinSourcePercentage,
    minumanPercentage,
    rasaDominanPercentage,
    bebanHarian: {
      bebanPikiran,
      bebanAktivitas,
    },
    updatedAt: new Date(),
  };

  if (userEmail) {
    doc.userEmail = userEmail;
  }

  return doc;
}

function requestJson(method, urlStr, token, bodyObj) {
  return new Promise((resolve, reject) => {
    const url = new URL(urlStr);
    const body = bodyObj ? JSON.stringify(bodyObj) : null;
    const headers = {
      Authorization: `Bearer ${token}`,
    };
    if (body) {
      headers['Content-Type'] = 'application/json';
      headers['Content-Length'] = Buffer.byteLength(body);
    }
    const req = https.request(url, { method, headers }, (res) => {
      let data = '';
      res.on('data', (chunk) => (data += chunk));
      res.on('end', () => {
        try {
          const parsed = data ? JSON.parse(data) : {};
          if (res.statusCode >= 400) {
            reject(new Error(`HTTP ${res.statusCode}: ${JSON.stringify(parsed)}`));
          } else {
            resolve(parsed);
          }
        } catch (err) {
          reject(new Error(`HTTP ${res.statusCode}: ${data}`));
        }
      });
    });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

async function listAllDocuments(collectionPath, token) {
  const docs = [];
  let pageToken = '';
  while (true) {
    const sep = pageToken ? `?pageSize=300&pageToken=${encodeURIComponent(pageToken)}` : '?pageSize=300';
    const res = await requestJson('GET', `${BASE_URL}/${collectionPath}${sep}`, token);
    if (Array.isArray(res.documents)) {
      docs.push(...res.documents);
    }
    if (!res.nextPageToken) break;
    pageToken = res.nextPageToken;
  }
  return docs;
}

async function main() {
  const ac = auth.getGlobalDefaultAccount();
  if (!ac || !ac.tokens || !ac.tokens.refresh_token) {
    throw new Error('Tidak ada akun Firebase CLI yang login.');
  }
  const tokenObj = await auth.getAccessToken(ac.tokens.refresh_token, []);
  const token = tokenObj.access_token;
  console.log('Firebase CLI account:', ac.user?.email);

  const userDocs = await listAllDocuments('users', token);
  console.log(`Total user ditemukan: ${userDocs.length}`);

  let totalUsersSynced = 0;
  let totalSummariesSynced = 0;

  for (const userDoc of userDocs) {
    const uid = userDoc.name.split('/').pop();
    const userFields = {};
    for (const [k, v] of Object.entries(userDoc.fields || {})) {
      userFields[k] = fromFirestoreValue(v);
    }
    const userEmail = userFields.email || '';

    const entryDocs = await listAllDocuments(`users/${uid}/food_entries`, token);
    if (entryDocs.length === 0) continue;

    const groupedByDate = {};
    for (const eDoc of entryDocs) {
      const docId = eDoc.name.split('/').pop();
      const obj = { _docId: docId };
      for (const [k, v] of Object.entries(eDoc.fields || {})) {
        obj[k] = fromFirestoreValue(v);
      }
      if (!isValidDateString(obj.tanggal)) continue;
      if (!groupedByDate[obj.tanggal]) groupedByDate[obj.tanggal] = [];
      groupedByDate[obj.tanggal].push(obj);
    }

    const dates = Object.keys(groupedByDate).sort();
    if (dates.length === 0) continue;

    totalUsersSynced++;
    for (const tanggal of dates) {
      const summary = calculateSummary(uid, userEmail, tanggal, groupedByDate[tanggal]);
      const fields = toFirestoreValue(summary).mapValue.fields;
      const topDocId = `${uid}_${tanggal}`;

      await requestJson(
        'PATCH',
        `${BASE_URL}/users/${uid}/nutrition_summaries/${tanggal}`,
        token,
        { fields },
      );
      await requestJson(
        'PATCH',
        `${BASE_URL}/ringkasan_nutrisi_harian/${topDocId}`,
        token,
        { fields },
      );
      totalSummariesSynced++;
    }
    console.log(`  ✓ ${uid} (${userEmail || '-'}) -> ${dates.length} tanggal disinkronkan`);
  }

  console.log(
    `\nSelesai! ${totalSummariesSynced} ringkasan nutrisi harian dari ${totalUsersSynced} user telah disinkronkan ke:`,
  );
  console.log('  1. users/{uid}/nutrition_summaries/{tanggal}');
  console.log('  2. ringkasan_nutrisi_harian/{uid}_{tanggal}');
}

main().catch((err) => {
  console.error('Gagal sinkronisasi:', err);
  process.exit(1);
});
