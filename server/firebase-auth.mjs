import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const app = initializeApp({ projectId: 'focusflow-955c6' });

export function apiError(status, message, headers) {
  return Response.json({ error: message }, {
    status,
    headers: { 'Cache-Control': 'no-store', ...headers },
  });
}

export async function authorize(request) {
  const token = request.headers.get('authorization')?.match(/^Bearer (\S+)$/i);
  if (!token) return apiError(401, 'Sign in to continue.');
  try {
    const user = await getAuth(app).verifyIdToken(token[1]);
    if (!user.email_verified && !user.phone_number) {
      return apiError(403, 'Verify your email or sign in with a phone number.');
    }
    return null;
  } catch {
    return apiError(401, 'Sign in again to continue.');
  }
}
