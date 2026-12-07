"use client";

import * as React from "react";
import Image from "next/image";
import { MapPin } from "lucide-react";
import { Card } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Rating } from "@/components/shared/rating";
import { FavoriteButton } from "@/components/shared/favorite-button";
import { PriceDisplay } from "@/components/shared/price-display";
import { useTranslation } from "@/i18n";
import { PlacePhotoFallback } from "@/features/places/components/place-photo-fallback";
import { cn } from "@/lib/utils";
import { formatPlaceCategoryLabel } from "../utils/place-category-i18n";

export interface DestinationCardProps {
  id?: string;
  image?: string | null;
  name: string;
  location?: string;
  description?: string;
  rating?: number;
  reviewCount?: number;
  category?: string;
  primaryType?: string;
  categories?: string[];
  priceLevel?: 1 | 2 | 3 | 4;
  favorite?: boolean;
  tags?: string[];
  onFavoriteToggle?: (isFavorite: boolean) => void;
  onClick?: () => void;
  className?: string;
}

export function DestinationCard({
  image,
  name,
  location,
  description,
  rating,
  reviewCount,
  category,
  primaryType,
  categories,
  priceLevel,
  favorite = false,
  tags,
  onFavoriteToggle,
  onClick,
  className,
}: DestinationCardProps) {
  const { t } = useTranslation();
  const [failedSrc, setFailedSrc] = React.useState<string | null>(null);

  const showImage = Boolean(image) && failedSrc !== image;

  return (
    <Card
      onClick={onClick}
      className={cn(
        "group overflow-hidden rounded-xl border border-border bg-card shadow-sm hover:shadow-md transition-all cursor-pointer flex flex-col h-full",
        className,
      )}
    >
      <div className="relative aspect-[4/3] w-full overflow-hidden bg-muted">
        {showImage && image ? (
          <Image
            src={image}
            alt={name}
            fill
            unoptimized
            sizes="(max-width: 768px) 100vw, (max-width: 1200px) 50vw, 33vw"
            onError={() => setFailedSrc(image)}
            className="object-cover transition-transform duration-300 group-hover:scale-105"
          />
        ) : (
          <PlacePhotoFallback
            primaryType={primaryType ?? category}
            categories={categories}
            variant="card"
          />
        )}
        <div className="absolute top-3 right-3 z-10">
          <FavoriteButton isFavorite={favorite} onToggle={onFavoriteToggle} />
        </div>
        {category && (
          <div className="absolute top-3 left-3 z-10">
            <Badge
              variant="secondary"
              className="bg-background/80 backdrop-blur font-medium capitalize"
            >
              {formatPlaceCategoryLabel(category, t)}
            </Badge>
          </div>
        )}
      </div>

      <div className="p-4 flex flex-col flex-1 justify-between gap-3">
        <div className="space-y-1.5">
          <div className="flex items-start justify-between gap-2">
            <h3 className="font-semibold text-base text-foreground group-hover:text-primary transition-colors line-clamp-1">
              {name}
            </h3>
            {priceLevel !== undefined && (
              <PriceDisplay
                priceLevel={priceLevel}
                className="shrink-0 mt-0.5"
              />
            )}
          </div>

          {location && (
            <div className="flex items-center gap-1 text-xs text-muted-foreground">
              <MapPin className="h-3.5 w-3.5 text-primary shrink-0" />
              <span className="line-clamp-1">{location}</span>
            </div>
          )}

          {description && (
            <p className="text-xs text-muted-foreground line-clamp-2 mt-1">
              {description}
            </p>
          )}
        </div>

        <div className="pt-2 border-t border-border flex items-center justify-between gap-2 mt-auto">
          {typeof rating === "number" && rating > 0 ? (
            <Rating value={rating} reviewCount={reviewCount} />
          ) : (
            <span className="text-xs text-muted-foreground">
              {t("landing.card.newDestination")}
            </span>
          )}

          {tags && tags.length > 0 && (
            <div className="flex items-center gap-1 overflow-hidden">
              {tags.slice(0, 2).map((tag) => (
                <Badge
                  key={tag}
                  variant="outline"
                  className="text-micro px-1.5 py-0 capitalize"
                >
                  {formatPlaceCategoryLabel(tag, t)}
                </Badge>
              ))}
            </div>
          )}
        </div>
      </div>
    </Card>
  );
}
