import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter, Trend } from 'k6/metrics';

const authDuration = new Trend('quiz_auth_duration', true);
const startDuration = new Trend('quiz_start_duration', true);
const answerDuration = new Trend('quiz_answer_duration', true);
const authFailures = new Counter('quiz_auth_failures');
const startFailures = new Counter('quiz_start_failures');
const answerFailures = new Counter('quiz_answer_failures');

const baseUrl = (__ENV.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = __ENV.SUPABASE_PUBLISHABLE_KEY || '';
const expectedProjectRef = __ENV.SUPABASE_PROJECT_REF || '';
const categoryId = __ENV.QUIZ_CATEGORY || 'culture';
const targetVUs = Number(__ENV.K6_TARGET_VUS || 100);
const userConfigPath =
  __ENV.K6_TEST_USERS_FILE || 'supabase/load-tests/test-users.local.json';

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
if (actualProjectRef === 'culfutvnfyouaibyphtu') {
  throw new Error('Load testing the legacy Game-scodo project is blocked.');
}
if (!Number.isInteger(targetVUs) || targetVUs < 1 || targetVUs > 10000) {
  throw new Error('K6_TARGET_VUS must be an integer from 1 through 10000.');
}

const userConfig = JSON.parse(open(userConfigPath));
if (
  !userConfig ||
  typeof userConfig.emailPrefix !== 'string' ||
  typeof userConfig.emailDomain !== 'string' ||
  typeof userConfig.password !== 'string' ||
  !Number.isInteger(userConfig.firstUserNumber || 1) ||
  !Number.isInteger(userConfig.userCount) ||
  userConfig.userCount < targetVUs ||
  userConfig.password.length < 12
) {
  throw new Error(
    'The local synthetic-user config must define emailPrefix, emailDomain, password (12+ chars), firstUserNumber, and userCount >= K6_TARGET_VUS.',
  );
}

const firstUserNumber = userConfig.firstUserNumber || 1;
let vuAccessToken = null;

function buildStages(maxVUs) {
  const levels = [10, 50, 100, 250, 500, 1000, 2500, 5000, 10000]
    .filter((level) => level < maxVUs);
  const stages = levels.map((target) => ({
    duration: target >= 1000 ? '2m' : '1m',
    target,
  }));
  stages.push({ duration: '2m', target: maxVUs });
  stages.push({ duration: '1m', target: 0 });
  return stages;
}

export const options = {
  discardResponseBodies: false,
  scenarios: {
    real_solo_quiz_flow: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: buildStages(targetVUs),
      gracefulRampDown: '30s',
      gracefulStop: '30s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.02'],
    quiz_auth_failures: ['count<10'],
    quiz_start_failures: ['count<100'],
    quiz_answer_failures: ['count<100'],
    quiz_auth_duration: ['p(95)<1500', 'p(99)<3000'],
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

function emailForVu(vu) {
  const number = String(firstUserNumber + vu - 1).padStart(5, '0');
  return userConfig.emailPrefix + number + '@' + userConfig.emailDomain;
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

function authenticateVu() {
  const response = http.post(
    baseUrl + '/auth/v1/token?grant_type=password',
    JSON.stringify({
      email: emailForVu(__VU),
      password: userConfig.password,
    }),
    {
      headers: {
        apikey: publishableKey,
        'Content-Type': 'application/json',
      },
      timeout: '15s',
      tags: { application: 'maydan', environment: 'development', phase: 'auth' },
    },
  );

  authDuration.add(response.timings.duration);
  const valid = check(response, {
    'unique VU test account authenticates': (res) => res.status === 200,
    'VU receives access token': (res) => Boolean(res.json('access_token')),
  });
  if (!valid) {
    authFailures.add(1);
    return null;
  }
  return response.json('access_token');
}

export function setup() {
  // Preflight validates only the first synthetic account. Each VU logs in
  // with its own account from default(), so no token or identity is shared.
  const response = http.post(
    baseUrl + '/auth/v1/token?grant_type=password',
    JSON.stringify({
      email: emailForVu(1),
      password: userConfig.password,
    }),
    {
      headers: {
        apikey: publishableKey,
        'Content-Type': 'application/json',
      },
      timeout: '15s',
    },
  );
  if (!check(response, {
    'first synthetic test account is ready': (res) => res.status === 200,
  })) {
    throw new Error('The first synthetic test account could not authenticate.');
  }
  return { projectRef: actualProjectRef, targetVUs };
}

export default function (data) {
  if (!vuAccessToken) {
    vuAccessToken = authenticateVu();
  }
  if (!vuAccessToken) {
    sleep(1);
    return;
  }

  const start = rpc(
    'start_solo_quiz',
    {
      p_category_id: categoryId,
      p_question_count: 5,
      p_idempotency_key: newUuid(),
    },
    vuAccessToken,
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
    const questionOptions = question.options;
    if (
      !Array.isArray(questionOptions) ||
      questionOptions.length !== 4 ||
      !questionOptions[0].key
    ) {
      answerFailures.add(1);
      continue;
    }

    const answer = rpc(
      'submit_solo_quiz_answer',
      {
        p_session_id: session.session_id,
        p_question_id: question.question_id,
        p_option_key: String(questionOptions[0].key),
        p_elapsed_ms: 12000,
        p_idempotency_key: newUuid(),
      },
      vuAccessToken,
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
