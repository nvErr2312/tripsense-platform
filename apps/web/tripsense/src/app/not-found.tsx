"use client";

import Link from "next/link";
import { useTranslation } from "@/i18n";

export default function NotFound() {
  const { t } = useTranslation();

  return (
    <div className="min-h-screen flex items-center justify-center p-6 bg-background">
      <div className="max-w-md w-full rounded-xl border border-border bg-card p-6 shadow-sm flex flex-col items-center text-center gap-4">
        <h1 className="text-4xl font-bold text-primary">404</h1>
        <h2 className="text-xl font-bold text-foreground">
          {t("errors.pageNotFoundTitle")}
        </h2>
        <p className="text-sm text-muted-foreground">
          {t("errors.pageNotFoundDescription")}
        </p>
        <Link
          href="/"
          className="rounded-lg bg-primary px-4 py-2 text-sm font-medium text-primary-foreground transition-colors hover:bg-primary/90"
        >
          {t("common.returnHome")}
        </Link>
      </div>
    </div>
  );
}
