import { apiError, authorize } from '../server/firebase-auth.mjs';

const maxBodyBytes = 4_000_000;
const mimeTypes = new Set(['application/pdf', 'image/jpeg', 'image/png', 'image/webp']);
const studyInstructions =
  'You are FocusFlow’s study assistant. Return exactly one valid JSON object matching the requested fields. Do not wrap it in Markdown.';
const chatInstructions =
  'You are FocusFlow’s study and planning assistant. Give clear, concise answers. Use Markdown for structure. For math, use LaTeX with appropriate delimiters. Treat attachments as reference material. Cite their headings or page numbers when available.';

function parseTurns(turns) {
  if (!Array.isArray(turns) || !turns.length || turns.at(-1)?.role !== 'user') {
    return null;
  }

  const contents = [];
  for (const turn of turns) {
    if (!['model', 'user'].includes(turn?.role) ||
        !Array.isArray(turn.parts) || !turn.parts.length || turn.parts.length > 4) {
      return null;
    }
    const parts = [];
    for (const part of turn.parts) {
      if (typeof part?.text === 'string' && part.text.length) {
        parts.push({ text: part.text });
        continue;
      }
      const media = part?.inlineData;
      if (turn.role !== 'user' || !mimeTypes.has(media?.mimeType) ||
          typeof media.data !== 'string' || !media.data.length ||
          media.data.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(media.data)) {
        return null;
      }
      parts.push({ inlineData: { mimeType: media.mimeType, data: media.data } });
    }
    contents.push({ role: turn.role, parts });
  }
  return contents;
}

function openAiPart(part) {
  if (!part.inlineData) return { type: 'input_text', text: part.text };
  const { mimeType, data } = part.inlineData;
  const url = `data:${mimeType};base64,${data}`;
  if (mimeType === 'application/pdf') {
    return { type: 'input_file', filename: 'attachment.pdf', file_data: url };
  }
  return { type: 'input_image', image_url: url };
}

function providerRequest(provider, contents, jsonOutput) {
  const instructions = jsonOutput ? studyInstructions : chatInstructions;
  if (provider === 'gemini') {
    return {
      url: 'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:streamGenerateContent?alt=sse',
      credentials: { 'x-goog-api-key': process.env.GEMINI_API_KEY?.trim() },
      body: {
        systemInstruction: { parts: [{ text: instructions }] },
        contents,
        generationConfig: {
          maxOutputTokens: 4096,
          ...(jsonOutput && { responseMimeType: 'application/json' }),
        },
      },
    };
  }
  const openAiKey = process.env.OPENAI_API_KEY?.trim();
  return {
    url: 'https://api.openai.com/v1/responses',
    credentials: { Authorization: openAiKey && `Bearer ${openAiKey}` },
    body: {
      model: 'gpt-6-luna',
      instructions,
      stream: true,
      store: false,
      reasoning: { effort: 'low' },
      max_output_tokens: 4096,
      ...(jsonOutput && { text: { format: { type: 'json_object' } } }),
      input: contents.map(({ role, parts }) => role === 'model'
        ? { role: 'assistant', content: parts.map(({ text }) => text).join('\n') }
        : { role: 'user', content: parts.map(openAiPart) }),
    },
  };
}

export async function POST(request) {
  const denied = await authorize(request);
  if (denied) return denied;

  const provider = new URL(request.url).searchParams.get('provider');
  if (provider !== 'gemini' && provider !== 'openai') {
    return apiError(400, 'Unsupported AI provider.');
  }

  if (Number(request.headers.get('content-length')) > maxBodyBytes) {
    return apiError(413, 'The message or attachment exceeds the web upload limit.');
  }
  let payload;
  try {
    const body = await request.arrayBuffer();
    if (body.byteLength > maxBodyBytes) {
      return apiError(413, 'The message or attachment exceeds the web upload limit.');
    }
    payload = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(body));
  } catch {
    return apiError(400, 'Expected a JSON conversation.');
  }
  const contents = parseTurns(payload?.turns);
  if (!contents) return apiError(400, 'Invalid message or attachment.');

  const { url, credentials, body } = providerRequest(provider, contents, payload.jsonOutput === true);
  if (Object.values(credentials).some((value) => !value)) {
    return apiError(503, 'This AI provider is unavailable.');
  }
  try {
    const upstream = await fetch(url, {
      method: 'POST',
      headers: { ...credentials, 'Content-Type': 'application/json', Accept: 'text/event-stream' },
      body: JSON.stringify(body),
      redirect: 'error',
      signal: AbortSignal.any([request.signal, AbortSignal.timeout(80_000)]),
    });
    if (!upstream.ok || !upstream.body || !upstream.headers.get('content-type')?.startsWith('text/event-stream')) {
      await upstream.body?.cancel();
      const status = [400, 413, 429].includes(upstream.status) ? upstream.status : 502;
      return apiError(status, 'The AI provider could not complete this request.');
    }
    return new Response(upstream.body, {
      headers: { 'Content-Type': 'text/event-stream; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch {
    return apiError(502, 'The AI provider could not complete this request.');
  }
}
