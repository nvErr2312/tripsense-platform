import * as React from "react";
import { describe, expect, it } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { I18nProvider } from "@/i18n";
import { ChatHeader } from "../chat-header";

describe("ChatHeader flexible budget & date localization", () => {
  it("renders 'Linh hoạt' (never hardcoded English 'Flexible') in Vietnamese locale", () => {
    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="vi">
        <ChatHeader
          chatTitle="Chuyến đi Đà Nẵng"
          tripPreferences={{
            where: { location: "Đà Nẵng", isRoadTrip: false },
            when: { type: "dates", startDate: "2026-12-03", endDate: "2026-12-04" },
            budget: { mode: "FLEXIBLE" },
          }}
        />
      </I18nProvider>,
    );

    expect(html).toContain("Đà Nẵng");
    expect(html).toContain("3 – 4 thg 12");
    expect(html).toContain("Linh hoạt");
    expect(html).not.toContain("Flexible");
  });

  it("renders 'Flexible' in English locale", () => {
    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="en">
        <ChatHeader
          chatTitle="Da Nang Trip"
          tripPreferences={{
            where: { location: "Da Nang", isRoadTrip: false },
            when: { type: "dates", startDate: "2026-12-03", endDate: "2026-12-04" },
            budget: { mode: "FLEXIBLE" },
          }}
        />
      </I18nProvider>,
    );

    expect(html).toContain("Flexible");
    expect(html).not.toContain("Linh hoạt");
  });
});
