// revoke-apple-signin
//
// Called by Movie Library when someone deletes their friends account. App Store
// guideline 5.1.1(v) asks apps that use Sign in with Apple to revoke the
// user's tokens when their account is deleted. That call must be signed with
// the Sign in with Apple private key, which can't ship inside the app, so it
// happens here.
//
// The app sends a fresh, one-time authorization code from Sign in with Apple
// (the person confirms with Face ID right before deleting). This function
// trades the code for a token and revokes it. Nothing is stored.
//
// Secrets (supabase secrets set ...):
//   APPLE_TEAM_ID      Your 10-character Team ID.
//   APPLE_KEY_ID       The Key ID of the Sign in with Apple key.
//   APPLE_CLIENT_ID    The app's bundle ID: brownk1.MovieCollection
//   APPLE_PRIVATE_KEY  The contents of the AuthKey_XXXXXXXXXX.p8 file.
//
// Deploy without Supabase's JWT check, since the app has no Supabase login;
// the one-time Apple code is what authorizes the request:
//   supabase functions deploy revoke-apple-signin --no-verify-jwt

const APPLE = "https://appleid.apple.com";

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return json({ error: "Use POST." }, 405);
  }

  let authorizationCode: unknown;
  try {
    ({ authorizationCode } = await request.json());
  } catch {
    return json({ error: "Send JSON like {\"authorizationCode\": \"...\"}." }, 400);
  }
  if (typeof authorizationCode !== "string" || authorizationCode.length === 0 || authorizationCode.length > 2048) {
    return json({ error: "Missing authorizationCode." }, 400);
  }

  const clientID = Deno.env.get("APPLE_CLIENT_ID");
  if (!clientID) return json({ error: "The function isn't configured." }, 500);

  let clientSecret: string;
  try {
    clientSecret = await makeClientSecret(clientID);
  } catch (error) {
    console.error("Couldn't sign the client secret", error);
    return json({ error: "The function isn't configured." }, 500);
  }

  // 1. Trade the one-time code for tokens.
  const tokenResponse = await fetch(`${APPLE}/auth/token`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      code: authorizationCode,
      grant_type: "authorization_code",
    }),
  });
  if (!tokenResponse.ok) {
    // Usually an expired or reused code (they last five minutes).
    return json({ error: "Apple didn't accept the code.", detail: await tokenResponse.text() }, 400);
  }
  const tokens = await tokenResponse.json();
  const token: string | undefined = tokens.refresh_token ?? tokens.access_token;
  const tokenType = tokens.refresh_token ? "refresh_token" : "access_token";
  if (!token) return json({ error: "Apple didn't return a token." }, 502);

  // 2. Revoke it. This also removes Movie Library from the person's
  //    "Sign in with Apple" list in their Apple Account settings.
  const revokeResponse = await fetch(`${APPLE}/auth/revoke`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      token,
      token_type_hint: tokenType,
    }),
  });
  if (!revokeResponse.ok) {
    return json({ error: "Apple didn't revoke the token.", detail: await revokeResponse.text() }, 502);
  }

  return json({ revoked: true }, 200);
});

/** The short-lived ES256 JWT Apple wants as the client secret. */
async function makeClientSecret(clientID: string): Promise<string> {
  const teamID = requireEnv("APPLE_TEAM_ID");
  const keyID = requireEnv("APPLE_KEY_ID");
  const privateKeyPEM = requireEnv("APPLE_PRIVATE_KEY");

  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "ES256", kid: keyID };
  const payload = { iss: teamID, iat: now, exp: now + 300, aud: APPLE, sub: clientID };
  const signingInput = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(payload))}`;

  const keyData = Uint8Array.from(
    atob(privateKeyPEM.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")),
    (character) => character.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey("pkcs8", keyData, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  // WebCrypto returns the raw r||s signature, which is what ES256 uses.
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(signingInput));
  return `${signingInput}.${base64url(new Uint8Array(signature))}`;
}

function requireEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing secret ${name}`);
  return value;
}

function base64url(input: string | Uint8Array): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}
