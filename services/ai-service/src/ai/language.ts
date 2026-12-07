/**
 * Deterministic 3-tier language resolver for TripSense AI Chat.
 *
 * Priority chain:
 *   1. Explicit user override in the current turn ("Reply in English", "Trả lời bằng tiếng Việt", "Explain in Japanese")
 *   2. Language of the user's latest message (supports accented & unaccented Vietnamese, English containing Vietnamese place names, and non-Latin scripts)
 *   3. Recent conversation continuity (for short/ambiguous replies like "2", "OK", "Đà Nẵng")
 *   4. User's UI locale anchor ("en" | "vi")
 */

export type UiLocale = "vi" | "en";
export type ResolvedLanguageCode = "vi" | "en" | "other";
export type LanguageResolutionSource = "explicit" | "message" | "history" | "ui_locale";

export interface ResolvedResponseLanguage {
  code: ResolvedLanguageCode;
  /** Safe allowlisted label for LLM instruction (never raw user input). */
  label: string;
  source: LanguageResolutionSource;
  uiLocale: UiLocale;
}

const VI_DIACRITICS_REGEX =
  /[ăâđêôơưàáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]/i;

const EN_KEYWORDS = new Set([
  "i",
  "you",
  "we",
  "my",
  "our",
  "your",
  "me",
  "the",
  "a",
  "an",
  "is",
  "are",
  "was",
  "were",
  "be",
  "can",
  "could",
  "would",
  "should",
  "will",
  "do",
  "does",
  "did",
  "have",
  "has",
  "to",
  "for",
  "in",
  "on",
  "at",
  "with",
  "from",
  "about",
  "of",
  "and",
  "or",
  "but",
  "not",
  "what",
  "where",
  "when",
  "how",
  "which",
  "who",
  "why",
  "please",
  "thanks",
  "thank",
  "hello",
  "hi",
  "hey",
  "plan",
  "trip",
  "itinerary",
  "travel",
  "visit",
  "stay",
  "stays",
  "hotel",
  "hotels",
  "resort",
  "room",
  "rooms",
  "book",
  "booking",
  "reserve",
  "reservation",
  "table",
  "restaurant",
  "restaurants",
  "food",
  "eat",
  "dining",
  "seafood",
  "cafe",
  "coffee",
  "beach",
  "beaches",
  "weather",
  "forecast",
  "budget",
  "cheap",
  "luxury",
  "best",
  "top",
  "good",
  "nice",
  "near",
  "around",
  "day",
  "days",
  "night",
  "nights",
  "people",
  "person",
  "adults",
  "kids",
  "children",
  "family",
  "couple",
  "solo",
  "friends",
  "rent",
  "rental",
  "motorbike",
  "scooter",
  "car",
  "suggest",
  "recommend",
  "recommendations",
  "find",
  "show",
  "give",
  "tell",
  "help",
  "want",
  "need",
  "looking",
  "change",
  "replace",
  "remove",
  "delete",
  "add",
  "move",
  "swap",
  "update",
  "schedule",
  "morning",
  "afternoon",
  "evening",
  "dinner",
  "lunch",
  "breakfast",
  "next",
  "weekend",
  "month",
  "week",
  "attractions",
  "places",
  "things",
  "tips",
  "cost",
  "price",
  "menu",
]);

const STRONG_SINGLE_EN_WORDS = new Set([
  "hello",
  "hi",
  "hey",
  "thanks",
  "thank",
  "yes",
  "nope",
  "sure",
  "weather",
  "hotels",
  "restaurants",
  "itinerary",
  "help",
]);

const VI_ACCENTED_WORDS = new Set([
  "tôi",
  "mình",
  "bạn",
  "giúp",
  "hãy",
  "lên",
  "kế",
  "hoạch",
  "lịch",
  "trình",
  "du",
  "ngày",
  "đêm",
  "khách",
  "sạn",
  "quán",
  "ăn",
  "nhà",
  "hàng",
  "đặt",
  "bàn",
  "phòng",
  "thuê",
  "xe",
  "thời",
  "tiết",
  "gợi",
  "ý",
  "địa",
  "điểm",
  "ngân",
  "sách",
  "người",
  "thích",
  "tránh",
  "đi",
  "đến",
  "tại",
  "ở",
  "của",
  "không",
  "nhé",
  "nha",
  "ạ",
  "với",
  "bao",
  "nhiêu",
  "đổi",
  "thêm",
  "xóa",
  "xoá",
  "tìm",
  "ngon",
  "đặc",
  "sản",
  "biển",
  "sáng",
  "trưa",
  "chiều",
  "tối",
  "gần",
  "rẻ",
  "đẹp",
  "cho",
  "muốn",
  "cần",
  "hỏi",
  "xem",
  "mấy",
  "nào",
  "đâu",
  "sao",
  "thế",
  "được",
  "chưa",
  "rồi",
  "chào",
  "cảm",
  "ơn",
  "vâng",
  "dạ",
  "ừ",
  "chuyến",
  "cùng",
  "gia",
  "đình",
  "cặp",
  "đôi",
  "hải",
  "sản",
  "cà",
  "phê",
  "tháng",
  "tuần",
  "này",
  "sau",
  "giá",
  "tốt",
  "nhất",
  "nổi",
  "tiếng",
]);

const VI_UNACCENTED_PHRASES = [
  "ke hoach",
  "lich trinh",
  "du lich",
  "khach san",
  "quan an",
  "nha hang",
  "an gi",
  "o dau",
  "thoi tiet",
  "goi y",
  "dat ban",
  "dat phong",
  "thue xe",
  "ngan sach",
  "cho minh",
  "cho toi",
  "giup minh",
  "giup toi",
  "xin chao",
  "cam on",
  "bao nhieu",
  "the nao",
  "nhu the nao",
  "dia diem",
  "dac san",
  "gia re",
  "di choi",
  "buoi toi",
  "buoi sang",
  "buoi trua",
  "buoi chieu",
  "hai san",
  "chuyen di",
  "gia dinh",
  "cap doi",
  "khong thich",
];

const VI_UNACCENTED_WORDS = new Set([
  "khong",
  "duoc",
  "nhieu",
  "ngay",
  "nguoi",
  "thich",
  "tranh",
  "muon",
  "nhe",
  "nha",
  "minh",
  "toi",
  "giup",
  "quan",
  "ngon",
  "dep",
  "gan",
  "them",
  "xoa",
  "tim",
  "xem",
  "chao",
  "khach",
  "san",
  "chuyen",
  "thang",
  "tuan",
  "buoi",
  "trua",
  "chieu",
  "sang",
  "ngan",
  "sach",
  "thue",
  "phong",
  "ban",
  "di",
  "cho",
  "o",
  "dau",
  "gi",
  "voi",
  "cua",
  "nhung",
  "cac",
  "nay",
  "do",
  "nhat",
]);

const EXPLICIT_OTHER_LANGUAGES: Array<{ pattern: RegExp; label: string }> = [
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+japanese\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+nhật)/i,
    label: "Japanese",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+korean\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+hàn)/i,
    label: "Korean",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+(?:chinese|mandarin)\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+(?:trung|hoa))/i,
    label: "Chinese",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+french\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+pháp)/i,
    label: "French",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+spanish\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+tây\s+ban\s+nha)/i,
    label: "Spanish",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+german\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+đức)/i,
    label: "German",
  },
  {
    pattern:
      /(?:\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+thai\b|(?:trả\s+lời|nói|viết|giải\s+thích|dùng|chat|dịch|chuyển\s+sang)\s+(?:bằng\s+|sang\s+|qua\s+)?tiếng\s+thái)/i,
    label: "Thai",
  },
];

function foldAscii(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "d")
    .toLowerCase();
}

function stripNoise(raw: string): string {
  return raw
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/https?:\/\/\S+/gi, " ")
    .replace(/\s+/g, " ")
    .trim();
}

/**
 * Safely normalizes an untrusted UI locale string or Accept-Language header
 * into the strict allowlist `"vi" | "en"`.
 */
export function normalizeUiLocale(
  rawLocale?: string | null,
  acceptLanguage?: string | null,
): UiLocale {
  const candidates = [rawLocale, acceptLanguage];
  for (const candidate of candidates) {
    if (!candidate || typeof candidate !== "string") continue;
    const primary = candidate.split(",")[0]?.split(";")[0]?.trim().toLowerCase();
    if (!primary) continue;
    if (primary === "en" || primary.startsWith("en-") || primary.startsWith("en_")) {
      return "en";
    }
    if (primary === "vi" || primary.startsWith("vi-") || primary.startsWith("vi_")) {
      return "vi";
    }
  }
  return "vi";
}

export function detectExplicitLanguageOverride(
  rawText?: string | null,
): { code: ResolvedLanguageCode; label: string } | null {
  const text = stripNoise(rawText || "");
  if (!text) return null;

  if (
    /\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+english\b/i.test(
      text,
    ) ||
    /\benglish\s+(?:please|only)\b/i.test(text) ||
    /(?:trả\s+lời|tra\s+loi|nói|noi|viết|viet|giải\s+thích|giai\s+thich|dùng|dung|chat|dịch|dich|chuyển\s+sang|chuyen\s+sang|đổi\s+sang|doi\s+sang)\s+(?:cho\s+(?:tôi|mình|toi|minh)\s+)?(?:bằng\s+|bang\s+|sang\s+|qua\s+)?tiếng\s+anh\b/i.test(
      text,
    ) ||
    /\b(?:bằng|bang)\s+tiếng\s+anh\b/i.test(text)
  ) {
    return { code: "en", label: "English" };
  }

  if (
    /\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate|switch|use)\b[^.!?\n]{0,24}\bin\s+vietnamese\b/i.test(
      text,
    ) ||
    /\bvietnamese\s+(?:please|only)\b/i.test(text) ||
    /(?:trả\s+lời|tra\s+loi|nói|noi|viết|viet|giải\s+thích|giai\s+thich|dùng|dung|chat|dịch|dich|chuyển\s+sang|chuyen\s+sang|đổi\s+sang|doi\s+sang)\s+(?:cho\s+(?:tôi|mình|toi|minh)\s+)?(?:bằng\s+|bang\s+|sang\s+|qua\s+)?tiếng\s+việt\b/i.test(
      text,
    ) ||
    /\b(?:bằng|bang)\s+tiếng\s+việt\b/i.test(text)
  ) {
    return { code: "vi", label: "Vietnamese" };
  }

  for (const entry of EXPLICIT_OTHER_LANGUAGES) {
    if (entry.pattern.test(text)) {
      return { code: "other", label: entry.label };
    }
  }

  return null;
}

export function detectMessageLanguage(
  rawText?: string | null,
): { code: ResolvedLanguageCode; label: string } | null {
  const text = stripNoise(rawText || "");
  if (!text) return null;

  // Non-Latin script detection (fast & unambiguous)
  if (/[\u3040-\u30ff]/.test(text)) {
    return { code: "other", label: "Japanese" };
  }
  if (/[\uac00-\ud7af\u1100-\u11ff]/.test(text)) {
    return { code: "other", label: "Korean" };
  }
  if (/[\u4e00-\u9fff]/.test(text)) {
    return { code: "other", label: "Chinese" };
  }
  if (/[\u0e00-\u0e7f]/.test(text)) {
    return { code: "other", label: "Thai" };
  }
  if (/[\u0400-\u04ff\u0600-\u06ff\u0900-\u097f]/.test(text)) {
    return {
      code: "other",
      label: "the same language as the user's latest message",
    };
  }

  const lower = text.toLowerCase();
  const folded = foldAscii(text);
  const rawTokens = lower.match(/[\p{L}\p{N}']+/gu) ?? [];
  const wordTokens = rawTokens.filter((tok) => /\p{L}/u.test(tok));

  if (wordTokens.length === 0) {
    return null;
  }

  // Short universal acknowledgements are ambiguous
  if (
    wordTokens.length === 1 &&
    /^(?:ok|oke|okay|k|uh|um|hmm|haha|hihi)$/i.test(wordTokens[0])
  ) {
    return null;
  }

  const hasViDiacritics = VI_DIACRITICS_REGEX.test(text);
  const foldedTokens = folded.match(/[a-z]+/g) ?? [];

  let enScore = 0;
  for (const tok of foldedTokens) {
    if (EN_KEYWORDS.has(tok)) {
      enScore += 1;
    }
  }

  let viAccentedScore = 0;
  for (const tok of wordTokens) {
    if (VI_ACCENTED_WORDS.has(tok)) {
      viAccentedScore += 1;
    }
  }

  let viPhraseScore = 0;
  for (const phrase of VI_UNACCENTED_PHRASES) {
    if (folded.includes(phrase)) {
      viPhraseScore += 2;
    }
  }

  let viUnaccentedWordScore = 0;
  for (const tok of foldedTokens) {
    if (VI_UNACCENTED_WORDS.has(tok)) {
      viUnaccentedWordScore += 1;
    }
  }

  const viScore = hasViDiacritics
    ? Math.max(viAccentedScore, viPhraseScore)
    : viPhraseScore + viUnaccentedWordScore;

  // 1. Clearly English (even when referencing accented Vietnamese proper nouns like "Plan a 3-day trip to Đà Nẵng")
  if (enScore >= 2 && enScore > viScore) {
    return { code: "en", label: "English" };
  }

  // 2. Clearly Vietnamese (accented or unaccented)
  if (viScore >= 2 && viScore >= enScore) {
    return { code: "vi", label: "Vietnamese" };
  }

  // 3. Accented Vietnamese with at least 1 Vietnamese stop/action word (e.g. "Đà Nẵng ăn gì?", "Thời tiết Huế")
  if (hasViDiacritics && viAccentedScore >= 1 && enScore === 0) {
    return { code: "vi", label: "Vietnamese" };
  }

  // 4. Longer accented Vietnamese phrase without English grammar words
  if (hasViDiacritics && wordTokens.length >= 4 && enScore === 0) {
    return { code: "vi", label: "Vietnamese" };
  }

  // 5. Short unambiguous English (e.g. "hello", "thanks", "3 days", "next weekend")
  if (
    !hasViDiacritics &&
    viScore === 0 &&
    enScore >= 1 &&
    (STRONG_SINGLE_EN_WORDS.has(foldedTokens[0] || "") ||
      rawTokens.length >= 2)
  ) {
    return { code: "en", label: "English" };
  }

  // 6. Short accented Vietnamese single word (e.g. "chào", "cảm ơn", "vâng", "dạ")
  if (hasViDiacritics && viAccentedScore >= 1 && enScore === 0) {
    return { code: "vi", label: "Vietnamese" };
  }

  // Ambiguous (e.g. bare destination name "Đà Nẵng", "Da Nang", "My Khe")
  return null;
}

export function resolveResponseLanguage(input: {
  userText?: string | null;
  uiLocale?: UiLocale;
  recentUserMessages?: string[];
}): ResolvedResponseLanguage {
  const uiLocale: UiLocale = input.uiLocale === "en" ? "en" : "vi";
  const currentText = input.userText ?? "";

  // Tier 1: Explicit user override in current message
  const explicit = detectExplicitLanguageOverride(currentText);
  if (explicit) {
    return { ...explicit, source: "explicit", uiLocale };
  }

  // Tier 2: Clear language of current message
  const detected = detectMessageLanguage(currentText);
  if (detected) {
    return { ...detected, source: "message", uiLocale };
  }

  // Tier 3: Recent conversation continuity for short/ambiguous follow-ups ("2", "OK", "Da Nang")
  if (Array.isArray(input.recentUserMessages) && input.recentUserMessages.length > 0) {
    const recent = [...input.recentUserMessages].reverse();
    let inspected = 0;
    for (let i = 0; i < recent.length && inspected < 4; i += 1) {
      const prev = recent[i]?.trim();
      if (!prev) continue;
      if (i === 0 && prev === currentText.trim()) continue;
      inspected += 1;
      const prevResolved =
        detectExplicitLanguageOverride(prev) ?? detectMessageLanguage(prev);
      if (prevResolved) {
        return { ...prevResolved, source: "history", uiLocale };
      }
    }
  }

  // Tier 4: User UI locale anchor
  return {
    code: uiLocale,
    label: uiLocale === "en" ? "English" : "Vietnamese",
    source: "ui_locale",
    uiLocale,
  };
}
