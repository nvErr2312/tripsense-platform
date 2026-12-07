"use client";

import * as React from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { AlertCircle } from "lucide-react";
import { useAuth, getAuthErrorMessage, isUserAdmin, isUserPartner } from "@/features/auth";
import { AuthModal } from "@/features/auth/components/auth-modal";
import { sanitizeReturnUrl } from "@/lib/url-utils";
import { useTranslation } from "@/i18n";
import { siteConfig } from "@/config/site";

export default function LoginPage() {
  const router = useRouter();
  const { login } = useAuth();
  const { t } = useTranslation();

  const [email, setEmail] = React.useState("");
  const [password, setPassword] = React.useState("");
  const [loading, setLoading] = React.useState(false);
  const [errorMsg, setErrorMsg] = React.useState("");
  const [showForgotModal, setShowForgotModal] = React.useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (loading) return;

    if (!email.trim() || !email.includes("@")) {
      setErrorMsg(t("auth.invalidEmail"));
      return;
    }
    if (!password) {
      setErrorMsg(t("auth.passwordRequired"));
      return;
    }

    setLoading(true);
    setErrorMsg("");

    try {
      const response = await login({ email: email.trim(), password });
      const rawParam =
        typeof window !== "undefined"
          ? new URLSearchParams(window.location.search).get("returnUrl")
          : null;
      const safeReturn = sanitizeReturnUrl(rawParam, "");
      const isAdmin = isUserAdmin(response.data?.user);
      const isPartner = isUserPartner(response.data?.user);
      const destination =
        safeReturn || (isAdmin ? "/admin" : isPartner ? "/partner" : "/explore");
      router.replace(destination);
    } catch (err: unknown) {
      setErrorMsg(
        getAuthErrorMessage(err, t("errors.badCredentials"), t),
      );
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="w-full rounded-3xl border border-border bg-card p-6 sm:p-8 shadow-xl text-card-foreground">
      <div className="flex flex-col items-center text-center space-y-2 mb-6">
        <h1 className="text-2xl font-bold tracking-tight text-foreground">
          {t("auth.loginPageTitle", { name: siteConfig.name })}
        </h1>
        <p className="text-xs text-muted-foreground">
          {t("auth.loginPageSubtitle")}
        </p>
      </div>

      {errorMsg && (
        <div
          role="alert"
          className="mb-4 w-full flex items-start gap-2.5 text-xs font-medium text-destructive bg-destructive/10 border border-destructive/20 p-3 rounded-2xl text-left break-words"
        >
          <AlertCircle className="h-4 w-4 shrink-0 mt-0.5 text-destructive" />
          <span className="flex-1 leading-relaxed">{errorMsg}</span>
        </div>
      )}

      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="space-y-1.5">
          <label
            htmlFor="login-email"
            className="text-xs font-medium text-muted-foreground"
          >
            {t("auth.email")}
          </label>
          <Input
            id="login-email"
            type="email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder={t("auth.emailPlaceholder")}
            autoComplete="email"
            disabled={loading}
            className="h-11 rounded-xl px-3.5 text-sm"
            autoFocus
          />
        </div>

        <div className="space-y-1.5">
          <div className="flex items-center justify-between">
            <label
              htmlFor="login-password"
              className="text-xs font-medium text-muted-foreground"
            >
              {t("auth.password")}
            </label>
            <button
              type="button"
              onClick={() => setShowForgotModal(true)}
              className="text-xs font-medium text-primary hover:underline"
            >
              {t("auth.forgotPassword")}
            </button>
          </div>
          <Input
            id="login-password"
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="••••••••"
            autoComplete="current-password"
            disabled={loading}
            className="h-11 rounded-xl px-3.5 text-sm"
          />
        </div>

        <Button
          type="submit"
          disabled={loading}
          loading={loading}
          loadingText={t("auth.loggingIn")}
          className="w-full h-11 rounded-xl font-semibold text-sm shadow-sm mt-2"
        >
          {t("auth.login")}
        </Button>
      </form>

      <div className="mt-6 text-center text-xs text-muted-foreground">
        {t("auth.noAccount")}{" "}
        <Link
          href="/register"
          className="font-semibold text-primary hover:underline underline-offset-4"
        >
          {t("auth.registerNow")}
        </Link>
      </div>

      <AuthModal
        open={showForgotModal}
        onOpenChange={setShowForgotModal}
        initialStep="forgot-password"
      />
    </div>
  );
}
