import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter, Trend } from 'k6/metrics';

const startDuration = new Trend('quiz_start_duration', true);
const answerDuration = new Trend('quiz_answer_duration', true);
const startFailures = new Counter('quiz_start_failures');
const answerFailures = new Counter('quiz_answer_failures');

const baseUrl = (__ENV.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = __ENV.SUPABASE_PUBLISHABLE_KEY || '';
const expectedProjectRef = __ENV.SUPABASE_PROJECT_REF || '';
const email = __ENV.SUPABASE_TEST_EMAIL || '';
const password = __ENV.SUPABASE_TEST_PASSWORD || '';
const categoryId = __ENV.QUIZ_CATEGORY || 'culture';

if (__ENV.APP_ENV !== 'development' || __ENV.ALLOW_LOAD_TESTS !== 'true') {
  throw new Error('Load tests are locked to an explicitly approved development environment.');
}
if (!baseUrl.startsWith('https://') || !publishableKey || !expectedProjectRef) {
  throw new Error('Set SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY and SUPABASE_PROJECT_REF.');
}
const actualProjectRef = baseUrl.replace('https://', '').split('.')[0];
if (actualProjectRef !== expectedProjectRef) {
  throw new Error('SUPABASE_URL does not match the explicitly supplied development project ref.');
}
if (!email || !password) {
  throw new Error('Supply a dedicated synthetic SUPABASE_TEST_EMAIL and SUPABASE_TEST_PASSWORD.');
}

export const options = {
  discardResponseBodies: false,
  scenarios: {
    real_solo_quiz_flow: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '1m', target: 10 },
        { duration: '1m', target: 50 },
        { duration: '1m', target: 100 },
        { duration: '1m', target: 250 },
        { duration: '1m', target: 500 },
        { duration: '2m', target: 1000 },
        { duration: '2m', target: 2500 },
        { duration: '2m', target: 5000 },
        { duration: '2m', target: 10000 },
        { duration: '1m', target: 0 },
      ],
      gracefulRampDown: '30s',
      gracefulStop: '30s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.02'],
    quiz_start_failures: ['count<100'],
    quiz_answer_failures: ['count<100'],
    quiz_start_duration: ['p(95)<1500', 'p(99)<3000'],
    quiz_answer_duration: ['p(95)<1500', 'p(99)<3000'],
  },
};

function newUuid() {
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (char) => {
    const value = Math.floor(Math.random() * 16);
    return (char === 'x' ? value : (value & 0x3) | 0x8).toString(16);
  });
}

function apiParams(token) {
  return {
    headers: {
      apikey: publishableKey,
      Authorization: 'Bearer ' + token,
      'Content-Type': 'application/json',
    },
    timeout: '15s',
    tags: { application: 'maydan', environment: 'development' },
  };
}

function rpc(name, body, token) {
  return http.post(
    baseUrl + '/rest/v1/rpc/' + name,
    JSON.stringify(body),
    apiParams(token),
  );
}

export function setup() {
  const response = http.post(
    baseUrl + '/auth/v1/token?grant_type=password',
    JSON.stringify({ email, password }),
    {
      headers: {
        apikey: publishableKey,
        'Content-Type': 'application/json',
      },
      timeout: '15s',
    },
  );

  const valid = check(response, {
    'test account authenticated': (res) => res.status === 200,
    'access token returned': (res) => Boolean(res.json('access_token')),
  });
  if (!valid) {
    throw new Error('Development test account login failed. Verify Auth setup and test credentials.');
  }
  return { accessToken: response.json('access_token') };
}

export default function (data) {
  const token = data.accessToken;
  const start = rpc(
    'start_solo_quiz',
    {
      p_category_id: categoryId,
      p_question_count: 5,
      p_idempotency_key: newUuid(),
    },
    token,
  );

  startDuration.add(start.timings.duration);
  const startOk = check(start, {
    'quiz session starts': (res) => res.status === 200,
    'five server-assigned questions returned': (res) => {
      if (res.status !== 200) return false;
      try {
        const payload = res.json();
        return payload.question_count === 5 &&
          Array.isArray(payload.questions) &&
          payload.questions.length === 5;
      } catch (_) {
        return false;
      }
    },
  });

  if (!startOk) {
    startFailures.add(1);
    sleep(1);
    return;
  }

  const session = start.json();
  for (const question of session.questions) {
    const options = question.options;
    if (!Array.isArray(options) || options.length !== 4 || !options[0].key) {
      answerFailures.add(1);
      continue;
    }

    const answer = rpc(
      'submit_solo_quiz_answer',
      {
        p_session_id: session.session_id,
        p_question_id: question.question_id,
        p_option_key: String(options[0].key),
        p_elapsed_ms: 12000,
        p_idempotency_key: newUuid(),
      },
      token,
    );

    answerDuration.add(answer.timings.duration);
    const answerOk = check(answer, {
      'server accepts answer and returns verification': (res) => {
        if (res.status !== 200) return false;
        try {
          const payload = res.json();
          return typeof payload.is_correct === 'boolean' &&
            typeof payload.points_earned === 'number';
        } catch (_) {
          return false;
        }
      },
    });
    if (!answerOk) answerFailures.add(1);
  }

  sleep(0.5);
}
