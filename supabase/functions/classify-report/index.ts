// Supabase Edge Function: classify-report
//
// Purpose:
//   Classifies extracted medical report text into:
//     "Heart" | "Blood Pressure" | "Sugar"
//   using Google Gemini API. The API key lives ONLY in Supabase Secrets
//   (GEMINI_API_KEY) — never inside the Flutter APK.
//
// Privacy:
//   - Requires a logged-in Supabase user (Authorization header / JWT).
//   - NEVER logs report text, tokens, or personal data.
//   - Only accepts up to 6,000 characters of already-redacted text.
//
// Required Supabase Secret:
//   GEMINI_API_KEY  -> your free key from Google AI Studio
// Optional Supabase Secret:
//   GEMINI_MODEL    -> defaults to "gemini-3.5-flash-lite"

const ALLOWED_CATEGORIES = ["Heart", "Blood Pressure", "Sugar"] as const;
const MAX_TEXT_CHARS = 6000;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  // Require an authenticated session header (JWT is also verified by Supabase).
  const authHeader = req.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return jsonResponse({ error: "Unauthorized" }, 401);
  }

  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) {
    return jsonResponse({ error: "Server AI key is not configured" }, 503);
  }

  const model = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite";

  let rawText = "";
  try {
    const payload = await req.json();
    if (typeof payload?.text !== "string") {
      return jsonResponse({ error: "Missing text field" }, 400);
    }
    rawText = payload.text.trim().slice(0, MAX_TEXT_CHARS);
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }

  if (rawText.length < 15) {
    return jsonResponse({ error: "Text too short to classify" }, 400);
  }

  const prompt = [
    "You classify medical lab/clinic report text into exactly one category:",
    '- "Heart" (ECG, EKG, echocardiogram, lipid profile, cholesterol, troponin, cardiology)',
    '- "Blood Pressure" (systolic, diastolic, hypertension, ABPM, mmHg BP logs)',
    '- "Sugar" (fasting glucose, blood sugar, HbA1c, diabetes, insulin, OGTT)',
    "Return strict JSON matching the schema.",
    'Set "reason" to ONE short plain-English sentence (max 18 words) naming the key clinical evidence.',
    "Do NOT repeat any patient names, phone numbers, or ID numbers in the reason.",
    "",
    "Report text:",
    rawText,
  ].join("\n");

  const geminiUrl =
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;

  try {
    const upstream = await fetch(geminiUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": apiKey,
      },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompt }] }],
        generationConfig: {
          temperature: 0.1,
          maxOutputTokens: 160,
          responseMimeType: "application/json",
          responseSchema: {
            type: "OBJECT",
            properties: {
              category: {
                type: "STRING",
                enum: [...ALLOWED_CATEGORIES],
              },
              confidence: {
                type: "NUMBER",
              },
              reason: {
                type: "STRING",
              },
            },
            required: ["category", "confidence", "reason"],
          },
        },
      }),
    });

    if (upstream.status === 429) {
      return jsonResponse({ error: "Rate limit exceeded" }, 429);
    }
    if (!upstream.ok) {
      return jsonResponse({ error: "Upstream AI error" }, 502);
    }

    const geminiData = await upstream.json();
    const contentText =
      geminiData?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
    if (typeof contentText !== "string" || contentText.trim().length === 0) {
      return jsonResponse({ error: "Empty AI response" }, 502);
    }

    const parsed = JSON.parse(contentText);
    const category = parsed?.category;
    const confidence = Number(parsed?.confidence);
    const reason = typeof parsed?.reason === "string" ? parsed.reason.trim() : "";

    if (
      !ALLOWED_CATEGORIES.includes(category) ||
      !Number.isFinite(confidence) ||
      reason.length === 0
    ) {
      return jsonResponse({ error: "Invalid AI classification format" }, 502);
    }

    return jsonResponse({
      category,
      confidence: Math.max(0, Math.min(1, Number(confidence.toFixed(2)))),
      reason: reason.slice(0, 200),
    });
  } catch {
    return jsonResponse({ error: "Classification failed" }, 502);
  }
});
