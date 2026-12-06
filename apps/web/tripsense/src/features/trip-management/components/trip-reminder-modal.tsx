"use client";

import * as React from "react";
import {
  BellRing,
  Calendar,
  CheckCircle,
  Clock,
  HardDrive,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";

export interface TripReminderSettings {
  remind1DayBefore: boolean;
  remind3DaysBefore: boolean;
  remindActivity1HourBefore: boolean;
}

const DEFAULT_REMINDER_SETTINGS: TripReminderSettings = {
  remind1DayBefore: true,
  remind3DaysBefore: false,
  remindActivity1HourBefore: true,
};

function readStoredReminders(storageKey: string): TripReminderSettings {
  if (
    typeof window !== "undefined" &&
    typeof window.localStorage?.getItem === "function"
  ) {
    try {
      const stored = window.localStorage.getItem(storageKey);
      if (stored) {
        const parsed = JSON.parse(stored);
        if (parsed && typeof parsed === "object") {
          return {
            ...DEFAULT_REMINDER_SETTINGS,
            ...(parsed as Partial<TripReminderSettings>),
          };
        }
      }
    } catch {
      // Ignore malformed storage entries
    }
  }
  return DEFAULT_REMINDER_SETTINGS;
}

export function TripReminderModal({
  open,
  onOpenChange,
  tripId,
  tripName,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  tripId: string;
  tripName: string;
}) {
  const { t } = useTranslation();
  const storageKey = `tripsense:reminders:${tripId}`;

  const [loadedKey, setLoadedKey] = React.useState(storageKey);
  const [settings, setSettings] = React.useState<TripReminderSettings>(() =>
    readStoredReminders(storageKey),
  );
  const [saved, setSaved] = React.useState(false);
  const [permissionNotice, setPermissionNotice] = React.useState<string | null>(
    null,
  );
  const savedTimerRef = React.useRef<ReturnType<typeof setTimeout> | null>(
    null,
  );

  if (loadedKey !== storageKey) {
    setLoadedKey(storageKey);
    setSettings(readStoredReminders(storageKey));
  }

  React.useEffect(() => {
    return () => {
      if (savedTimerRef.current) {
        clearTimeout(savedTimerRef.current);
      }
    };
  }, []);

  const handleToggle = (key: keyof TripReminderSettings) => {
    const updated = { ...settings, [key]: !settings[key] };
    setSettings(updated);
    if (
      typeof window !== "undefined" &&
      typeof window.localStorage?.setItem === "function"
    ) {
      try {
        window.localStorage.setItem(storageKey, JSON.stringify(updated));
        setSaved(true);
        if (savedTimerRef.current) clearTimeout(savedTimerRef.current);
        savedTimerRef.current = setTimeout(() => setSaved(false), 2000);
      } catch {
        // Ignore storage quota errors
      }
    }
  };

  const requestPermission = async () => {
    if (typeof window !== "undefined" && "Notification" in window) {
      const result = await Notification.requestPermission();
      setPermissionNotice(
        result === "granted"
          ? t("trip.reminders.browserEnabled")
          : t("trip.reminders.browserDenied"),
      );
    }
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-md rounded-3xl p-6">
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center gap-2">
            <BellRing className="h-5 w-5 text-primary" />
            <DialogTitle className="text-base font-bold">
              {t("trip.reminderSettingsTitle")}
            </DialogTitle>
          </div>
          <DialogDescription className="text-xs">
            {tripName} · {t("trip.reminderSettingsDesc")}
          </DialogDescription>
          <div className="pt-1">
            <span className="inline-flex items-center gap-1 rounded-full bg-muted/60 px-2 py-0.5 text-micro text-muted-foreground">
              <HardDrive className="size-3" />
              <span>{t("trip.localDeviceNotice")}</span>
            </span>
          </div>
        </DialogHeader>

        <div className="space-y-4 py-4 text-xs">
          <div className="flex items-center justify-between gap-3 p-3 rounded-xl border border-border/60 bg-card">
            <div className="space-y-0.5">
              <span className="font-semibold text-foreground flex items-center gap-1.5">
                <Calendar className="h-3.5 w-3.5 text-primary shrink-0" />
                <span>{t("trip.reminders.day1Title")}</span>
              </span>
              <p className="text-muted-foreground text-micro">
                {t("trip.reminders.day1Desc")}
              </p>
            </div>
            <Switch
              checked={settings.remind1DayBefore}
              onCheckedChange={() => handleToggle("remind1DayBefore")}
            />
          </div>

          <div className="flex items-center justify-between gap-3 p-3 rounded-xl border border-border/60 bg-card">
            <div className="space-y-0.5">
              <span className="font-semibold text-foreground flex items-center gap-1.5">
                <Calendar className="h-3.5 w-3.5 text-teal-600 shrink-0" />
                <span>{t("trip.reminders.day3Title")}</span>
              </span>
              <p className="text-muted-foreground text-micro">
                {t("trip.reminders.day3Desc")}
              </p>
            </div>
            <Switch
              checked={settings.remind3DaysBefore}
              onCheckedChange={() => handleToggle("remind3DaysBefore")}
            />
          </div>

          <div className="flex items-center justify-between gap-3 p-3 rounded-xl border border-border/60 bg-card">
            <div className="space-y-0.5">
              <span className="font-semibold text-foreground flex items-center gap-1.5">
                <Clock className="h-3.5 w-3.5 text-amber-600 shrink-0" />
                <span>{t("trip.reminders.activity1HourTitle")}</span>
              </span>
              <p className="text-muted-foreground text-micro">
                {t("trip.reminders.activity1HourDesc")}
              </p>
            </div>
            <Switch
              checked={settings.remindActivity1HourBefore}
              onCheckedChange={() => handleToggle("remindActivity1HourBefore")}
            />
          </div>

          {saved && (
            <p className="text-micro text-emerald-600 font-medium flex items-center gap-1">
              <CheckCircle className="h-3.5 w-3.5" />
              <span>{t("trip.reminders.savedNotice")}</span>
            </p>
          )}
          {permissionNotice && (
            <p className="text-micro text-muted-foreground">
              {permissionNotice}
            </p>
          )}
        </div>

        <div className="pt-2 border-t border-border/50 flex justify-between items-center gap-2">
          <Button
            variant="ghost"
            size="sm"
            onClick={requestPermission}
            className="text-micro text-muted-foreground"
          >
            {t("trip.reminders.browserPermissionBtn")}
          </Button>
          <Button size="sm" onClick={() => onOpenChange(false)}>
            {t("common.confirm")}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
