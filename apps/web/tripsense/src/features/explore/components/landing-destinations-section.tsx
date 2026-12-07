"use client";

import { ArrowRight } from "lucide-react";
import Link from "next/link";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { DestinationCard } from "./destination-card";
import { useTranslation } from "@/i18n";

export function LandingDestinationsSection() {
  const { t } = useTranslation();

  const popularDestinations = [
    {
      name: "Paris",
      location: t("landing.destinations.parisLoc"),
      description: t("landing.destinations.parisDesc"),
      image: "https://images.unsplash.com/photo-1502602898657-3e91760cbb34?w=600",
      rating: 4.9,
      reviewCount: 3420,
      category: t("landing.destinations.parisCat"),
      priceLevel: 3 as const,
      tags: ["Art", "Romance", "Food"],
    },
    {
      name: "Tokyo",
      location: t("landing.destinations.tokyoLoc"),
      description: t("landing.destinations.tokyoDesc"),
      image: "https://images.unsplash.com/photo-1540959733332-eab4deabeeaf?w=600",
      rating: 4.95,
      reviewCount: 5120,
      category: t("landing.destinations.tokyoCat"),
      priceLevel: 3 as const,
      tags: ["Technology", "Food", "Shopping"],
    },
    {
      name: "Swiss Alps",
      location: t("landing.destinations.swissLoc"),
      description: t("landing.destinations.swissDesc"),
      image: "https://images.unsplash.com/photo-1530122037265-a5f1f91d3b99?w=600",
      rating: 4.88,
      reviewCount: 1890,
      category: t("landing.destinations.swissCat"),
      priceLevel: 4 as const,
      tags: ["Nature", "Skiing", "Scenic"],
    },
  ];

  return (
    <section id="explore" className="py-16 md:py-24 bg-background">
      <div className="container max-w-7xl mx-auto px-4 sm:px-6 space-y-12">
        <div className="flex flex-col md:flex-row md:items-end justify-between gap-6">
          <div className="space-y-3 max-w-2xl">
            <Badge
              variant="outline"
              className="px-3.5 py-1 text-xs font-semibold rounded-full border-border"
            >
              {t("landing.destinations.badge")}
            </Badge>
            <h2 className="text-3xl sm:text-5xl font-bold tracking-tight text-foreground">
              {t("landing.destinations.title")}
            </h2>
            <p className="text-base text-muted-foreground">
              {t("landing.destinations.subtitle")}
            </p>
          </div>

          <Link href="/explore">
            <Button
              variant="outline"
              className="rounded-full gap-2 px-5 font-semibold shrink-0"
            >
              <span>{t("landing.destinations.viewAll")}</span>
              <ArrowRight className="h-4 w-4" />
            </Button>
          </Link>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-6">
          {popularDestinations.map((dest) => (
            <DestinationCard key={dest.name} {...dest} />
          ))}
        </div>
      </div>
    </section>
  );
}
