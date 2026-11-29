import { apiError, authorize } from '../server/firebase-auth.mjs';

function youtubeRequest(params) {
  const resource = params.get('resource');
  if (resource === 'search') {
    const query = params.get('q')?.trim();
    const pageToken = params.get('pageToken');
    if (!query || query.length > 320 || (pageToken !== null && !/^[A-Za-z0-9_=-]{1,256}$/.test(pageToken))) {
      return null;
    }
    return ['search', {
      part: 'snippet',
      type: 'video',
      q: query,
      videoEmbeddable: 'true',
      safeSearch: 'strict',
      maxResults: params.get('maxResults') === '25' ? '25' : '50',
      fields: 'nextPageToken,items(id/videoId)',
      ...(pageToken && { pageToken }),
    }];
  }
  if (resource === 'videos') {
    const ids = params.get('id')?.split(',');
    if (!ids || ids.length > 50 || !ids.every((id) => /^[A-Za-z0-9_-]{11}$/.test(id))) {
      return null;
    }
    return ['videos', {
      part: 'snippet,contentDetails,status',
      id: [...new Set(ids)].join(','),
      fields: 'items(id,snippet(title,description,tags,categoryId,channelId,channelTitle,liveBroadcastContent),contentDetails(duration),status(embeddable,privacyStatus))',
    }];
  }
  return null;
}

export async function GET(request) {
  const denied = await authorize(request);
  if (denied) return denied;

  const target = youtubeRequest(new URL(request.url).searchParams);
  if (!target) return apiError(400, 'Invalid YouTube search request.');
  const key = process.env.YOUTUBE_API_KEY?.trim();
  if (!key) return apiError(503, 'Live YouTube search is unavailable.');

  const [resource, params] = target;
  const url = new URL(`https://www.googleapis.com/youtube/v3/${resource}`);
  url.search = new URLSearchParams(params);
  try {
    const upstream = await fetch(url, {
      headers: { 'x-goog-api-key': key },
      redirect: 'error',
      signal: AbortSignal.any([request.signal, AbortSignal.timeout(7_000)]),
    });
    if (!upstream.ok) {
      await upstream.body?.cancel();
      return apiError(502, 'Live YouTube search is unavailable.');
    }
    return Response.json(await upstream.json(), { headers: { 'Cache-Control': 'no-store' } });
  } catch {
    return apiError(502, 'Live YouTube search is unavailable.');
  }
}
