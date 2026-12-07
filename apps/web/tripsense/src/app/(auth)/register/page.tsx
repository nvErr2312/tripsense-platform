"use client";

import * as React from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { AlertCircle } from "lucide-react";
import { useAuth, getAuthErrorMessage } from "@/features/auth";
import { useTranslation } from "@/i18n";
import { siteConfig } from "@/config/site";

export default function RegisterPage() {
  const router = useRouter();
  const { register } = useAuth();
  const { t } = useTranslation();

  const [email, setEmail] = React.useState("");
  const [password, setPassword] = React.useState("");
  const [confirmPassword, setConfirmPassword] = React.useState("");
  const [loading, setLoading] = React.useState(false);
  const [errorMsg, setErrorMsg] = React.useState("");
  const [successMsg, setSuccessMsg] = React.useState("");

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (loading) return;

    if (!email.trim() || !email.includes("@")) {
      setErrorMsg(t("auth.invalidEmail"));
      return;
    }
    if (!password || password.length < 6) {
      setErrorMsg(t("auth.minPasswordLength"));
      return;
    }
    if (password !== confirmPassword) {
      setErrorMsg(t("auth.passwordMismatch"));
      return;
    }

    setLoading(true);
    setErrorMsg("");

    try {
      await register({ email: email.trim(), password });
      setSuccessMsg(t("auth.registerRedirectSuccess"));
      setTimeout(() => {
        router.replace("/login");
      }, 1200);
    } catch (err: unknown) {
      setErrorMsg(
        getAuthErrorMessage(err, t("errors.emailInUse"), t),
      );
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="w-full rounded-3xl border border-border bg-card p-6 sm:p-8 shadow-xl text-card-foreground">
      <div className="flex flex-col items-center text-center space-y-2 mb-6">
        <h1 className="text-2xl font-bold tracking-tight text-foreground">
          {t("auth.registerPageTitle", { name: siteConfig.name })}
        </h1>
        <p className="text-xs text-muted-foreground">
          {t("auth.registerPageSubtitle")}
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

      {successMsg && (
        <div
          role="status"
          className="mb-4 w-full text-xs font-medium text-primary bg-primary/10 border border-primary/20 p-3 rounded-xl"
        >
          {successMsg}
        </div>
      )}

      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="space-y-1.5">
          <label
            htmlFor="register-email"
            className="text-xs font-medium text-muted-foreground"
          >
            {t("auth.email")}
          </label>
          <Input
            id="register-email"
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
          <label
            htmlFor="register-password"
            className="text-xs font-medium text-muted-foreground"
          >
            {t("auth.password")}
          </label>
          <Input
            id="register-password"
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder={t("auth.passwordPlaceholderMin6")}
            autoComplete="new-password"
            disabled={loading}
            className="h-11 rounded-xl px-3.5 text-sm"
          />
        </div>

        <div className="space-y-1.5">
          <label
            htmlFor="register-confirm-password"
            className="text-xs font-medium text-muted-foreground"
          >
            {t("auth.confirmPassword")}
          </label>
          <Input
            id="register-confirm-password"
            type="password"
            value={confirmPassword}
            onChange={(e) => setConfirmPassword(e.target.value)}
            placeholder={t("auth.reenterPasswordPlaceholder")}
            autoComplete="new-password"
            disabled={loading}
            className="h-11 rounded-xl px-3.5 text-sm"
          />
        </div>

        <Button
          type="submit"
          disabled={loading}
          loading={loading}
          loadingText={t("auth.creatingAccount")}
          className="w-full h-11 rounded-xl font-semibold text-sm shadow-sm mt-2"
        >
          {t("auth.registerButton")}
        </Button>
      </form>

      <div className="mt-6 text-center text-xs text-muted-foreground">
        {t("auth.alreadyHaveAccount")}{" "}
        <Link
          href="/login"
          className="font-semibold text-primary hover:underline underline-offset-4"
        >
          {t("auth.login")}
        </Link>
      </div>
    </div>
  );
}
