"use client";

import * as React from "react";
import {
  Flame,
  HeartPulse,
  PhoneCall,
  Shield,
  ShieldAlert,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";

const EMERGENCY_HOTLINES = [
  {
    number: "113",
    labelKey: "trip.safety.emergencyPolice",
    icon: ShieldAlert,
    color: "text-blue-600 bg-blue-500/10 border-blue-500/20",
  },
  {
    number: "115",
    labelKey: "trip.safety.emergencyMedical",
    icon: HeartPulse,
    color: "text-red-600 bg-red-500/10 border-red-500/20",
  },
  {
    number: "114",
    labelKey: "trip.safety.emergencyFire",
    icon: Flame,
    color: "text-amber-600 bg-amber-500/10 border-amber-500/20",
  },
] as const;

const TOURIST_SUPPORT_LINES = [
  {
    id: "danang",
    cityKey: "trip.safety.cityDaNang",
    phone: "0236.3550.111",
    descKey: "trip.safety.cityDaNangDesc",
  },
  {
    id: "hanoi",
    cityKey: "trip.safety.cityHanoi",
    phone: "024.3825.2222",
    descKey: "trip.safety.cityHanoiDesc",
  },
  {
    id: "hcmc",
    cityKey: "trip.safety.cityHcmc",
    phone: "1022",
    descKey: "trip.safety.cityHcmcDesc",
  },
  {
    id: "khanhhoa",
    cityKey: "trip.safety.cityKhanhHoa",
    phone: "0258.3528.000",
    descKey: "trip.safety.cityKhanhHoaDesc",
  },
] as const;

const SAFETY_TIPS = [
  {
    id: "belongings",
    titleKey: "trip.safety.tipBelongingsTitle",
    descKey: "trip.safety.tipBelongingsDesc",
  },
  {
    id: "transport",
    titleKey: "trip.safety.tipTransportTitle",
    descKey: "trip.safety.tipTransportDesc",
  },
  {
    id: "weather",
    titleKey: "trip.safety.tipWeatherTitle",
    descKey: "trip.safety.tipWeatherDesc",
  },
] as const;

export function TripSafetyGuideModal({
  open,
  onOpenChange,
  destination,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  destination: string;
}) {
  const { t } = useTranslation();

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-xl rounded-3xl p-6 max-h-[85vh] flex flex-col">
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center gap-2">
            <Shield className="h-5 w-5 text-primary" />
            <DialogTitle className="text-lg font-bold">
              {t("trip.safetyTitle")}
            </DialogTitle>
          </div>
          <DialogDescription className="text-xs">
            {t("trip.safetyDesc")} {destination}.
          </DialogDescription>
        </DialogHeader>

        <div className="flex-1 overflow-y-auto space-y-5 py-3 pr-1 text-xs">
          {/* Emergency Hotlines */}
          <div className="space-y-2.5">
            <h4 className="font-bold uppercase tracking-wider text-muted-foreground text-micro">
              {t("trip.nationalEmergency")}
            </h4>
            <div className="grid grid-cols-3 gap-2.5">
              {EMERGENCY_HOTLINES.map((item) => {
                const Icon = item.icon;
                return (
                  <a
                    key={item.number}
                    href={`tel:${item.number}`}
                    className={`flex flex-col items-center justify-center p-3 rounded-2xl border text-center transition-all hover:scale-[1.02] shadow-2xs ${item.color}`}
                  >
                    <Icon className="h-5 w-5 mb-1" />
                    <span className="text-base font-bold font-mono">
                      {item.number}
                    </span>
                    <span className="text-micro leading-tight mt-0.5 font-medium">
                      {t(item.labelKey)}
                    </span>
                  </a>
                );
              })}
            </div>
          </div>

          {/* Local Tourist Support */}
          <div className="space-y-2">
            <h4 className="font-bold uppercase tracking-wider text-muted-foreground text-micro">
              {t("trip.touristHotlines")}
            </h4>
            <div className="space-y-1.5">
              {TOURIST_SUPPORT_LINES.map((item) => (
                <div
                  key={item.id}
                  className="flex items-center justify-between p-2.5 rounded-xl border border-border/60 bg-card"
                >
                  <div>
                    <span className="font-bold text-foreground mr-1.5">
                      {t(item.cityKey)}:
                    </span>
                    <span className="text-muted-foreground text-micro">
                      {t(item.descKey)}
                    </span>
                  </div>
                  <a
                    href={`tel:${item.phone.replace(/[^0-9]/g, "")}`}
                    className="font-mono font-bold text-primary hover:underline flex items-center gap-1 shrink-0 ml-2"
                  >
                    <PhoneCall className="h-3 w-3" />
                    <span>{item.phone}</span>
                  </a>
                </div>
              ))}
            </div>
          </div>

          {/* Practical safety tips */}
          <div className="space-y-2 pt-1 border-t border-border/50">
            <h4 className="font-bold uppercase tracking-wider text-muted-foreground text-micro">
              {t("trip.safetyTipsTitle")}
            </h4>
            <div className="space-y-2">
              {SAFETY_TIPS.map((tip) => (
                <div
                  key={tip.id}
                  className="p-3 rounded-xl bg-muted/40 border border-border/40 space-y-0.5"
                >
                  <p className="font-semibold text-foreground text-xs">
                    {t(tip.titleKey)}
                  </p>
                  <p className="text-muted-foreground text-micro leading-relaxed">
                    {t(tip.descKey)}
                  </p>
                </div>
              ))}
            </div>
          </div>
        </div>

        <div className="pt-2 border-t border-border/50 flex justify-end">
          <Button
            variant="outline"
            size="sm"
            onClick={() => onOpenChange(false)}
          >
            {t("common.close")}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
