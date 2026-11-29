import assert from 'node:assert/strict';
import test from 'node:test';
import { getAuth } from 'firebase-admin/auth';
import { POST as ai } from '../api/ai.mjs';
import { GET as youtube } from '../api/youtube.mjs';

const root = 'https://focusflow.test';
const authorization = { Authorization: 'Bearer mock-firebase-token' };
const turns = [{ role: 'user', parts: [{ text: 'Explain derivatives.' }] }];

function aiRequest(provider, payload = { turns }, headers = authorization) {
  return new Request(`${root}/api/ai?provider=${provider}`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });
}

test('provider endpoints require valid Firebase sign-in', async () => {
  assert.equal((await ai(aiRequest('gemini', { turns }, {}))).status, 401);
  const forgedToken = { Authorization: 'Bearer invalid-token' };
  assert.equal((await youtube(new Request(`${root}/api/youtube?resource=search&q=math`, {
    headers: forgedToken,
  }))).status, 401);
});

test('unverified accounts cannot consume provider quota', async (t) => {
  t.mock.method(getAuth(), 'verifyIdToken', async () => ({ uid: 'test' }));
  t.mock.method(globalThis, 'fetch', () => assert.fail('Upstream called'));
  assert.equal((await ai(aiRequest('gemini'))).status, 403);
});

test('AI streams both providers with server credentials and fixed settings', async (t) => {
  t.mock.method(getAuth(), 'verifyIdToken', async (token) => {
    assert.equal(token, 'mock-firebase-token');
    return { email_verified: true };
  });
  const reply = 'data: {"result":"test delta"}\n\n';
  const requests = [];
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    requests.push([new URL(url), options.headers, JSON.parse(options.body)]);
    return new Response(reply, { headers: { 'Content-Type': 'text/event-stream' } });
  });

  for (const [name, secret] of [
    ['GEMINI_API_KEY', 'fixture-gemini'],
    ['OPENAI_API_KEY', 'fixture-openai'],
  ]) {
    const previous = process.env[name];
    process.env[name] = secret;
    t.after(() => {
      if (previous === undefined) delete process.env[name];
      else process.env[name] = previous;
    });
  }

  const pdf = { inlineData: { mimeType: 'application/pdf', data: 'UERG' } };
  const payload = {
    turns: [...turns, { role: 'user', parts: [pdf] }],
    jsonOutput: true,
    model: 'ignored',
    tools: [{ ignored: true }],
  };
  for (const provider of ['gemini', 'openai']) {
    const result = await ai(aiRequest(provider, payload));
    assert.equal(result.status, 200);
    assert.equal(result.headers.get('cache-control'), 'no-store');
    assert.equal(await result.text(), reply);
  }

  const [[geminiUrl, geminiHeaders, geminiBody], [openAiUrl, openAiHeaders, openAiBody]] = requests;
  assert.equal(geminiUrl.hostname, 'generativelanguage.googleapis.com');
  assert.equal(geminiHeaders['x-goog-api-key'], 'fixture-gemini');
  assert.equal(geminiBody.generationConfig.responseMimeType, 'application/json');
  assert.deepEqual(geminiBody.contents.at(-1).parts, [pdf]);
  assert.equal('tools' in geminiBody, false);
  assert.equal(openAiUrl.hostname, 'api.openai.com');
  assert.equal(openAiHeaders.Authorization, 'Bearer fixture-openai');
  assert.equal(openAiBody.model, 'gpt-6-luna');
  assert.equal(openAiBody.store, false);
  assert.equal(openAiBody.input.at(-1).content[0].file_data, 'data:application/pdf;base64,UERG');
  assert.equal('tools' in openAiBody, false);

  const invalid = { turns: [{ role: 'user', parts: [{ fileData: { fileUri: 'https://invalid.test' } }] }] };
  assert.equal((await ai(aiRequest('gemini', invalid))).status, 400);
  assert.equal((await ai(aiRequest('gemini', { turns }, {
    ...authorization, 'Content-Length': '4500000',
  }))).status, 413);
  assert.equal(requests.length, 2);
});

test('YouTube allows filtered search and video details only', async (t) => {
  t.mock.method(getAuth(), 'verifyIdToken', async () => ({ phone_number: '+12025550123' }));
  const previous = process.env.YOUTUBE_API_KEY;
  process.env.YOUTUBE_API_KEY = 'fixture-youtube';
  t.after(() => {
    if (previous === undefined) delete process.env.YOUTUBE_API_KEY;
    else process.env.YOUTUBE_API_KEY = previous;
  });
  const urls = [];
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    assert.equal(options.headers['x-goog-api-key'], 'fixture-youtube');
    urls.push(url);
    return Response.json({ items: [] });
  });
  const request = (query) => new Request(`${root}/api/youtube?${query}`, { headers: authorization });
  assert.equal((await youtube(request('resource=channels&q=math'))).status, 400);
  assert.equal((await youtube(request('resource=videos&id=invalid'))).status, 400);
  assert.equal((await youtube(request('resource=search&q=math&pageToken=ABC123&safeSearch=none'))).status, 200);
  assert.equal((await youtube(request('resource=videos&id=WUvTyaaNkzM'))).status, 200);
  assert.equal(urls.length, 2);
  assert.equal(urls[0].pathname, '/youtube/v3/search');
  assert.equal(urls[0].searchParams.get('pageToken'), 'ABC123');
  assert.equal(urls[0].searchParams.get('safeSearch'), 'strict');
  assert.equal(urls[1].pathname, '/youtube/v3/videos');
});
