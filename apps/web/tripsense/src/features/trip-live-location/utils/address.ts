/** Pure helpers for the address search box. */

export const MIN_ADDRESS_CHARS = 3;
export const MAX_ADDRESS_CHARS = 120;
export const MAX_FLAG_LABEL = 60;

/** Control characters out, runs of spaces squeezed, ends trimmed. */
export function cleanAddressQuery(raw: string): string {
  return raw.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim();
}

/** Enough to search for: at least three characters that are not spaces. */
export function isSearchable(query: string): boolean {
  const text = cleanAddressQuery(query);
  return text.replace(/ /g, "").length >= MIN_ADDRESS_CHARS && text.length <= MAX_ADDRESS_CHARS;
}

/** The flag's name taken from an address: its first line, cut to the length the server allows. */
export function flagLabelFrom(title: string): string {
  const text = cleanAddressQuery(title);
  return text.length <= MAX_FLAG_LABEL ? text : text.slice(0, MAX_FLAG_LABEL).trim();
}

/** Rounds a point so nearby positions share one cached search. */
export function nearKey(near: { lat: number; lng: number } | null): string {
  return near ? `${near.lat.toFixed(2)},${near.lng.toFixed(2)}` : "-";
}
