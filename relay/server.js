'use strict';

// ريليه الإشعارات.
//
// الداتابيز بتنادي السيرفر ده (تريجر على messages) لما رسالة تتخزن.
// السيرفر بيقرأ الرسالة بنفسه من Supabase بمفتاح الخدمة، وبيبعت FCM لباقي
// الأعضاء — ما عدا اللي قاعد قدام الشاشة دلوقتي.
//
// المفاتيح الحسّاسة (service_role و Firebase) بتفضل هنا على السيرفر،
// عمرها ما تدخل التطبيق.

const crypto = require('crypto');
const path = require('path');

const express = require('express');
const admin = require('firebase-admin');
const { createClient } = require('@supabase/supabase-js');
require('dotenv').config();

const PORT = Number(process.env.PORT || 8080);
const WEBHOOK_SECRET = process.env.PUSH_WEBHOOK_SECRET || '';
const ACTIVE_WINDOW_SECONDS = Number(process.env.ACTIVE_WINDOW_SECONDS || 30);
const SUPABASE_URL = process.env.SUPABASE_URL || '';
const SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || '';

if (!SUPABASE_URL || !SERVICE_KEY) {
  console.error('ناقص SUPABASE_URL أو SUPABASE_SERVICE_ROLE_KEY في .env');
  process.exit(1);
}
if (WEBHOOK_SECRET.length < 24) {
  console.error('PUSH_WEBHOOK_SECRET لازم 24 حرف على الأقل');
  process.exit(1);
}

function loadServiceAccount() {
  if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    return JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
  }
  const file = process.env.FIREBASE_SERVICE_ACCOUNT_FILE;
  if (!file) {
    throw new Error('محتاج FIREBASE_SERVICE_ACCOUNT_FILE أو FIREBASE_SERVICE_ACCOUNT_JSON');
  }
  return require(path.resolve(file));
}

admin.initializeApp({ credential: admin.credential.cert(loadServiceAccount()) });

const supabase = createClient(SUPABASE_URL, SERVICE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const app = express();
app.use(express.json({ limit: '64kb' }));

function secretMatches(given) {
  const a = crypto.createHash('sha256').update(String(given || '')).digest();
  const b = crypto.createHash('sha256').update(WEBHOOK_SECRET).digest();
  return crypto.timingSafeEqual(a, b);
}

// حد الإشعارات: ما ينفعش عضو في مجموعة كبيرة يغرق حد بالإشعارات.
// بنحتفظ بالعدّ في الذاكرة (خدمة واحدة على سيرفر واحد).
const MAX_PER_CHAT_PER_MINUTE = Number(process.env.MAX_PER_CHAT_PER_MINUTE || 5);
const notifyLog = new Map();

function underCap(chatId, userId) {
  const key = chatId + ':' + userId;
  const now = Date.now();
  const recent = (notifyLog.get(key) || []).filter((t) => now - t < 60000);
  if (recent.length >= MAX_PER_CHAT_PER_MINUTE) {
    notifyLog.set(key, recent);
    return false;
  }
  recent.push(now);
  notifyLog.set(key, recent);
  return true;
}

// منع التكرار لو الـ webhook اتنادى أكتر من مرة على نفس الرسالة
const recent = new Map();
function seenRecently(id) {
  const now = Date.now();
  for (const [key, at] of recent) {
    if (now - at > 60000) recent.delete(key);
  }
  if (recent.has(id)) return true;
  recent.set(id, now);
  return false;
}

app.get('/health', (_req, res) => res.json({ ok: true }));

/// إشعار مكالمة واردة.
///
/// زي إشعار الرسالة بالظبط: data-only، مفيش نص، والتطبيق هو اللي يقرر
/// يعرض إيه. الفرق إن ده بيروح للمتصل بيه بس، وبيتعرض كشاشة مكالمة
/// (flutter_callkit_incoming) مش كإشعار عادي.
async function handleCallPush(res, callId) {
  if (seenRecently('call:' + callId)) {
    return res.json({ skipped: 'duplicate' });
  }

  try {
    const { data: call, error: callError } = await supabase
      .from('call_sessions')
      .select('id, chat_id, caller_id, callee_id, status, started_at')
      .eq('id', callId)
      .maybeSingle();
    if (callError) throw callError;
    // مكالمة اتلغت أو انتهت قبل ما نوصلها: مفيش إشعار
    if (!call || call.status !== 'ringing') {
      return res.json({ skipped: 'not ringing' });
    }

    const { data: callerProfile } = await supabase
      .from('profiles')
      .select('display_name, username')
      .eq('id', call.caller_id)
      .maybeSingle();
    const callerName =
      (callerProfile && (callerProfile.display_name || callerProfile.username)) || '';

    const { data: tokens } = await supabase
      .from('device_tokens')
      .select('token')
      .eq('user_id', call.callee_id);
    const tokenList = (tokens || []).map((t) => t.token).filter(Boolean);
    if (tokenList.length === 0) return res.json({ sent: 0 });

    const result = await admin.messaging().sendEachForMulticast({
      tokens: tokenList.slice(0, 500),
      data: {
        type: 'incoming_call',
        call_id: call.id,
        chat_id: call.chat_id,
        caller_id: call.caller_id,
        caller_name: callerName,
      },
      android: {
        priority: 'high',
      },
    });

    const dead = [];
    result.responses.forEach((response, index) => {
      const code = (response.error && response.error.code) || '';
      if (
        code.indexOf('registration-token-not-registered') !== -1 ||
        code.indexOf('invalid-argument') !== -1
      ) {
        dead.push(tokenList[index]);
      }
    });
    if (dead.length > 0) {
      await supabase.from('device_tokens').delete().in('token', dead);
    }

    return res.json({ sent: result.successCount, failed: result.failureCount });
  } catch (error) {
    console.error('call push failed:', error);
    return res.status(500).json({ error: 'internal' });
  }
}

app.post('/push', async (req, res) => {
  if (!secretMatches(req.headers['x-webhook-secret'])) {
    return res.status(401).json({ error: 'unauthorized' });
  }

  // مكالمة واردة: التريجر بيبعت call_id بدل message_id.
  const callId = (req.body && req.body.call_id) || '';
  if (typeof callId === 'string' && callId.length >= 10) {
    return handleCallPush(res, callId);
  }

  const messageId = (req.body && (req.body.message_id || (req.body.record && req.body.record.id))) || '';
  if (typeof messageId !== 'string' || messageId.length < 10) {
    return res.status(400).json({ error: 'message_id required' });
  }
  if (seenRecently(messageId)) {
    return res.json({ skipped: 'duplicate' });
  }

  try {
    const { data: message, error: messageError } = await supabase
      .from('messages')
      .select('id, chat_id, sender_id, seq, deleted_at, type')
      .eq('id', messageId)
      .maybeSingle();
    if (messageError) throw messageError;
    if (!message || message.deleted_at) {
      return res.json({ skipped: 'not found' });
    }
    // رسالة نظام (زي "مكالمة فائتة") مالهاش إشعار: مفيش حد بعت حاجة
    if (message.type === 'system') {
      return res.json({ skipped: 'system message' });
    }

    const { data: members, error: membersError } = await supabase
      .from('chat_members')
      .select('user_id, muted_until')
      .eq('chat_id', message.chat_id)
      .neq('user_id', message.sender_id);
    if (membersError) throw membersError;

    // الكاتم المحادثة: مفيش إشعار ليه، لكن الرسالة عادية في الشات
    const mutedNow = Date.now();
    const memberIds = (members || [])
      .filter((m) => !m.muted_until || Date.parse(m.muted_until) <= mutedNow)
      .map((m) => m.user_id);
    if (memberIds.length === 0) return res.json({ sent: 0 });

    const { data: profiles } = await supabase
      .from('profiles')
      .select('id, display_name, username, last_seen_at')
      .in('id', memberIds);

    const cutoff = Date.now() - ACTIVE_WINDOW_SECONDS * 1000;
    const active = new Set(
      (profiles || [])
        .filter((p) => p.last_seen_at && Date.parse(p.last_seen_at) > cutoff)
        .map((p) => p.id),
    );
    const targets = memberIds.filter((id) => !active.has(id));
    if (targets.length === 0) {
      return res.json({ sent: 0, skipped: 'everyone is active' });
    }

    // حد الإشعارات لكل مستخدم في المحادثة الواحدة
    const capped = targets.filter((id) => underCap(message.chat_id, id));
    if (capped.length === 0) return res.json({ sent: 0, skipped: 'rate capped' });

    const { data: tokens } = await supabase
      .from('device_tokens')
      .select('token')
      .in('user_id', capped);

    const tokenList = (tokens || []).map((t) => t.token).filter(Boolean);
    if (tokenList.length === 0) return res.json({ sent: 0 });

    // data-only: مفيش نص رسالة ولا عنوان، فمفيش حاجة بتظهر على شاشة القفل.
    // التطبيق هو اللي بيقرر يعرض إيه لما يضيف معالج الإشعارات.
    const result = await admin.messaging().sendEachForMulticast({
      tokens: tokenList.slice(0, 500),
      data: {
        type: 'new_message',
        chat_id: message.chat_id,
        sender_id: message.sender_id,
        seq: String(message.seq || ''),
      },
      android: {
        priority: 'high',
      },
    });

    const dead = [];
    result.responses.forEach((response, index) => {
      const code = (response.error && response.error.code) || '';
      if (
        code.indexOf('registration-token-not-registered') !== -1 ||
        code.indexOf('invalid-argument') !== -1
      ) {
        dead.push(tokenList[index]);
      }
    });
    if (dead.length > 0) {
      await supabase.from('device_tokens').delete().in('token', dead);
    }

    return res.json({
      sent: result.successCount,
      failed: result.failureCount,
      deadTokens: dead.length,
      skippedActive: active.size,
      skippedCapped: targets.length - capped.length,
    });
  } catch (error) {
    console.error('push failed:', error);
    return res.status(500).json({ error: 'internal' });
  }
});

app.listen(PORT, () => {
  console.log('push relay شغال على البورت ' + PORT);
});
