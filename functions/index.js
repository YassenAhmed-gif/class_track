const admin = require("firebase-admin");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");

admin.initializeApp();

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
const DEFAULT_GEMINI_MODEL = process.env.GEMINI_MODEL || "gemini-2.5-flash";

function buildGenerateContentUrl(apiKey, model) {
  const encodedModel = encodeURIComponent(model);
  const encodedKey = encodeURIComponent(apiKey);
  if (apiKey.startsWith("AQ.")) {
    return `https://aiplatform.googleapis.com/v1/publishers/google/models/${encodedModel}:generateContent?key=${encodedKey}`;
  }
  return `https://generativelanguage.googleapis.com/v1beta/models/${encodedModel}:generateContent?key=${encodedKey}`;
}

/**
 * Returns authoritative server epoch time for session countdown sync.
 */
exports.getServerTime = onCall({ cors: true }, async () => {
  return { serverTimeMillis: Date.now() };
});

function validateGeneratedQuestions(rawQuestions) {
  if (!Array.isArray(rawQuestions) || rawQuestions.length !== 5) {
    throw new HttpsError(
      "internal",
      "AI service did not return exactly 5 questions.",
    );
  }

  return rawQuestions.map((q, index) => {
    const prompt = String(q?.prompt || "").trim();
    const options = Array.isArray(q?.options)
      ? q.options.map((o) => String(o || "").trim())
      : [];
    const correctOptionIndex = Number(q?.correctOptionIndex);
    const explanation = String(q?.explanation || "").trim();

    if (prompt.length < 5 || prompt.length > 500) {
      throw new HttpsError(
        "internal",
        `Generated question ${index + 1} has an invalid prompt length.`,
      );
    }
    const distinct = new Set(options.map((o) => o.toLowerCase()));
    if (
      options.length !== 4 ||
      options.some((o) => !o || o.length > 250) ||
      distinct.size !== 4
    ) {
      throw new HttpsError(
        "internal",
        `Generated question ${index + 1} must have 4 distinct non-empty options.`,
      );
    }
    if (
      !Number.isInteger(correctOptionIndex) ||
      correctOptionIndex < 0 ||
      correctOptionIndex > 3
    ) {
      throw new HttpsError(
        "internal",
        `Generated question ${index + 1} has an invalid correctOptionIndex.`,
      );
    }

    return {
      id: `q${index + 1}`,
      prompt,
      options,
      correctOptionIndex,
      explanation,
    };
  });
}

/**
 * Generates 5 university-level multiple-choice quiz questions using Gemini.
 *
 * Set the secret before deploying:
 *   firebase functions:secrets:set GEMINI_API_KEY
 *   firebase deploy --only functions
 */
exports.generateAiQuiz = onCall(
  {
    cors: true,
    secrets: [GEMINI_API_KEY],
    timeoutSeconds: 60,
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "You must be signed in to generate an AI quiz.",
      );
    }

    const userSnap = await admin
      .firestore()
      .collection("users")
      .doc(request.auth.uid)
      .get();
    if (!userSnap.exists || userSnap.data()?.role !== "teacher") {
      throw new HttpsError(
        "permission-denied",
        "Only teachers can generate AI quizzes.",
      );
    }

    const lectureTitle = String(request.data?.lectureTitle || "").trim();
    if (lectureTitle.length < 3 || lectureTitle.length > 150) {
      throw new HttpsError(
        "invalid-argument",
        "Lecture title must be between 3 and 150 characters.",
      );
    }

    const apiKey = GEMINI_API_KEY.value();
    if (!apiKey) {
      throw new HttpsError(
        "failed-precondition",
        "GEMINI_API_KEY secret is not configured on the server.",
      );
    }

    const startedAt = Date.now();
    const url = buildGenerateContentUrl(apiKey, DEFAULT_GEMINI_MODEL);

    const promptText = [
      `Create exactly 5 university-level multiple-choice questions for a lecture titled: "${lectureTitle}".`,
      "Each question must:",
      "- Test genuine conceptual understanding of the topic.",
      "- Have a clear prompt between 10 and 200 characters.",
      "- Have exactly 4 distinct, plausible answer options (each under 150 characters).",
      "- Specify correctOptionIndex (0, 1, 2, or 3).",
      "- Include a concise 1-sentence explanation.",
      "Vary the correctOptionIndex across the 5 questions.",
    ].join("\n");

    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ role: "user", parts: [{ text: promptText }] }],
        generationConfig: {
          temperature: 0.4,
          responseMimeType: "application/json",
          responseSchema: {
            type: "ARRAY",
            items: {
              type: "OBJECT",
              properties: {
                prompt: { type: "STRING" },
                options: {
                  type: "ARRAY",
                  items: { type: "STRING" },
                },
                correctOptionIndex: { type: "INTEGER" },
                explanation: { type: "STRING" },
              },
              required: [
                "prompt",
                "options",
                "correctOptionIndex",
                "explanation",
              ],
            },
          },
        },
      }),
    });

    if (!response.ok) {
      const errBody = await response.text();
      throw new HttpsError(
        "internal",
        `Gemini API error (${response.status}): ${errBody.slice(0, 300)}`,
      );
    }

    const payload = await response.json();
    const text = payload?.candidates?.[0]?.content?.parts?.[0]?.text;
    if (!text) {
      throw new HttpsError(
        "internal",
        "Gemini API returned an empty response.",
      );
    }

    let parsed;
    try {
      parsed = JSON.parse(text);
    } catch {
      throw new HttpsError(
        "internal",
        "Gemini API returned invalid JSON.",
      );
    }

    const questions = validateGeneratedQuestions(parsed);
    return {
      lectureTitle,
      questions,
      latencyMs: Date.now() - startedAt,
      model: DEFAULT_GEMINI_MODEL,
    };
  },
);
