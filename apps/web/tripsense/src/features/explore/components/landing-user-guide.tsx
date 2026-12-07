"use client";

import * as React from "react";
import {
  UserPlus,
  Compass,
  Sparkles,
  Users,
  ChevronDown,
  ArrowRight,
  HelpCircle,
} from "lucide-react";
import { Card } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";

interface LandingUserGuideProps {
  onOpenAuthModal?: (mode: "signin" | "signup", returnUrl?: string) => void;
}

const GUIDE_STEPS = [
  {
    key: "step1",
    icon: UserPlus,
    accentClass: "bg-amber-500/10 text-amber-600 dark:text-amber-400",
  },
  {
    key: "step2",
    icon: Compass,
    accentClass: "bg-sky-500/10 text-sky-600 dark:text-sky-400",
  },
  {
    key: "step3",
    icon: Sparkles,
    accentClass: "bg-primary/10 text-primary",
  },
  {
    key: "step4",
    icon: Users,
    accentClass: "bg-emerald-500/10 text-emerald-600 dark:text-emerald-400",
  },
] as const;

const FAQ_KEYS = ["q1", "q2", "q3", "q4"] as const;

export function LandingUserGuide({ onOpenAuthModal }: LandingUserGuideProps) {
  const { t } = useTranslation();
  const [openFaqKey, setOpenFaqKey] = React.useState<string>("q1");

  return (
    <section
      id="user-guide"
      className="py-16 md:py-24 bg-muted/30 border-y border-border/50"
    >
      <div className="container max-w-7xl mx-auto px-4 sm:px-6 space-y-12">
        {/* Section Heading */}
        <div className="text-center max-w-3xl mx-auto space-y-4">
          <Badge
            variant="outline"
            className="px-3.5 py-1 text-xs font-semibold rounded-full border-border bg-background"
          >
            {t("landing.userGuide.badge")}
          </Badge>
          <h2 className="text-3xl sm:text-5xl font-bold tracking-tight text-foreground">
            {t("landing.userGuide.title")}
          </h2>
          <p className="text-base sm:text-lg text-muted-foreground">
            {t("landing.userGuide.subtitle")}
          </p>
        </div>

        {/* 4-Step Quick-Start Cards */}
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
          {GUIDE_STEPS.map((step) => {
            const Icon = step.icon;
            return (
              <Card
                key={step.key}
                className="p-6 rounded-2xl border border-border bg-card shadow-2xs hover:shadow-md transition-all flex flex-col justify-between gap-4"
              >
                <div className="space-y-4">
                  <div className="flex items-center justify-between gap-2">
                    <div
                      className={cn(
                        "h-11 w-11 rounded-xl flex items-center justify-center shrink-0",
                        step.accentClass,
                      )}
                    >
                      <Icon className="h-5 w-5" />
                    </div>
                    <Badge
                      variant="secondary"
                      className="text-xs font-semibold rounded-full px-2.5 py-0.5"
                    >
                      {t(`landing.userGuide.steps.${step.key}.label`)}
                    </Badge>
                  </div>

                  <div className="space-y-2">
                    <h3 className="font-bold text-lg text-foreground leading-snug">
                      {t(`landing.userGuide.steps.${step.key}.title`)}
                    </h3>
                    <p className="text-sm text-muted-foreground leading-relaxed">
                      {t(`landing.userGuide.steps.${step.key}.desc`)}
                    </p>
                  </div>
                </div>

                <div className="pt-3 border-t border-border/60">
                  <span className="text-xs font-semibold text-primary">
                    {t(`landing.userGuide.steps.${step.key}.highlight`)}
                  </span>
                </div>
              </Card>
            );
          })}
        </div>

        {/* Quick FAQ & CTA */}
        <div className="max-w-4xl mx-auto space-y-6">
          <div className="flex items-center justify-center gap-2 text-sm font-bold text-foreground">
            <HelpCircle className="h-4 w-4 text-primary" />
            <h3>{t("landing.userGuide.faqTitle")}</h3>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
            {FAQ_KEYS.map((faqKey) => {
              const isOpen = openFaqKey === faqKey;
              return (
                <Card
                  key={faqKey}
                  className="rounded-xl border border-border bg-card overflow-hidden"
                >
                  <button
                    type="button"
                    aria-expanded={isOpen}
                    onClick={() => setOpenFaqKey(isOpen ? "" : faqKey)}
                    className="w-full p-4 text-left flex items-start justify-between gap-3 hover:bg-muted/40 transition-colors"
                  >
                    <span className="text-sm font-semibold text-foreground leading-snug">
                      {t(`landing.userGuide.faq.${faqKey}.q`)}
                    </span>
                    <ChevronDown
                      className={cn(
                        "h-4 w-4 text-muted-foreground shrink-0 mt-0.5 transition-transform duration-200",
                        isOpen && "rotate-180 text-primary",
                      )}
                    />
                  </button>
                  {isOpen && (
                    <div className="px-4 pb-4 text-sm text-muted-foreground leading-relaxed border-t border-border/50 pt-3">
                      {t(`landing.userGuide.faq.${faqKey}.a`)}
                    </div>
                  )}
                </Card>
              );
            })}
          </div>

          <div className="flex justify-center pt-2">
            <Button
              size="lg"
              onClick={() => onOpenAuthModal?.("signup", "/ai-planner")}
              className="rounded-full px-8 py-6 text-base font-semibold gap-2 shadow-sm"
            >
              <span>{t("landing.userGuide.cta")}</span>
              <ArrowRight className="h-4 w-4" />
            </Button>
          </div>
        </div>
      </div>
    </section>
  );
}

