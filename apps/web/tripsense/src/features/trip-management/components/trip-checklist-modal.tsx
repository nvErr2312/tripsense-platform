"use client";

import * as React from "react";
import {
  Check,
  HardDrive,
  ListTodo,
  Plus,
  RotateCcw,
  Trash2,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";

export interface ChecklistItem {
  id: string;
  text: string;
  presetKey?: string;
  category: "DOCUMENTS" | "CLOTHING" | "MEDICAL" | "TODO";
  completed: boolean;
}

const DEFAULT_PRESETS: Array<{
  presetKey: string;
  category: ChecklistItem["category"];
}> = [
  { presetKey: "trip.checklist.presetPassport", category: "DOCUMENTS" },
  { presetKey: "trip.checklist.presetTickets", category: "DOCUMENTS" },
  { presetKey: "trip.checklist.presetInsurance", category: "DOCUMENTS" },
  { presetKey: "trip.checklist.presetClothes", category: "CLOTHING" },
  { presetKey: "trip.checklist.presetJacket", category: "CLOTHING" },
  { presetKey: "trip.checklist.presetSunscreen", category: "MEDICAL" },
  { presetKey: "trip.checklist.presetMedicine", category: "MEDICAL" },
  { presetKey: "trip.checklist.presetCharger", category: "TODO" },
  { presetKey: "trip.checklist.presetHomeCheck", category: "TODO" },
  { presetKey: "trip.checklist.presetCash", category: "TODO" },
];

function createDefaultChecklistItems(
  t: (key: string) => string,
  idPrefix: string,
): ChecklistItem[] {
  return DEFAULT_PRESETS.map((preset, idx) => ({
    id: `${idPrefix}-${idx}`,
    presetKey: preset.presetKey,
    text: t(preset.presetKey),
    category: preset.category,
    completed: false,
  }));
}

function readStoredChecklist(
  storageKey: string,
  t: (key: string) => string,
): ChecklistItem[] {
  if (
    typeof window !== "undefined" &&
    typeof window.localStorage?.getItem === "function"
  ) {
    try {
      const stored = window.localStorage.getItem(storageKey);
      if (stored) {
        const parsed = JSON.parse(stored);
        if (Array.isArray(parsed)) {
          return parsed as ChecklistItem[];
        }
      }
    } catch {
      // Ignore malformed storage entries and fall back to defaults
    }
  }
  return createDefaultChecklistItems(t, "item-preset");
}

function writeStoredChecklist(storageKey: string, items: ChecklistItem[]) {
  if (
    typeof window !== "undefined" &&
    typeof window.localStorage?.setItem === "function"
  ) {
    try {
      window.localStorage.setItem(storageKey, JSON.stringify(items));
    } catch {
      // Ignore storage quota errors
    }
  }
}

export function TripChecklistModal({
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
  const storageKey = `tripsense:checklist:${tripId}`;

  const [loadedKey, setLoadedKey] = React.useState(storageKey);
  const [items, setItems] = React.useState<ChecklistItem[]>(() =>
    readStoredChecklist(storageKey, t),
  );
  const [newItemText, setNewItemText] = React.useState("");
  const [newCategory, setNewCategory] =
    React.useState<ChecklistItem["category"]>("TODO");

  if (loadedKey !== storageKey) {
    setLoadedKey(storageKey);
    setItems(readStoredChecklist(storageKey, t));
  }

  const saveItems = (updated: ChecklistItem[]) => {
    setItems(updated);
    writeStoredChecklist(storageKey, updated);
  };

  const toggleItem = (id: string) => {
    saveItems(
      items.map((it) =>
        it.id === id ? { ...it, completed: !it.completed } : it,
      ),
    );
  };

  const deleteItem = (id: string) => {
    saveItems(items.filter((it) => it.id !== id));
  };

  const handleAddItem = (e: React.FormEvent) => {
    e.preventDefault();
    if (!newItemText.trim()) return;

    const newItem: ChecklistItem = {
      id: `item-${Date.now()}`,
      text: newItemText.trim(),
      category: newCategory,
      completed: false,
    };

    saveItems([...items, newItem]);
    setNewItemText("");
  };

  const resetToPresets = () => {
    saveItems(createDefaultChecklistItems(t, `item-${Date.now()}`));
  };

  const completedCount = items.filter((it) => it.completed).length;
  const progressPercent =
    items.length > 0 ? Math.round((completedCount / items.length) * 100) : 0;

  const categories: {
    id: ChecklistItem["category"];
    label: string;
  }[] = [
    { id: "DOCUMENTS", label: t("trip.checklist.categoryDocuments") },
    { id: "CLOTHING", label: t("trip.checklist.categoryClothing") },
    { id: "MEDICAL", label: t("trip.checklist.categoryMedical") },
    { id: "TODO", label: t("trip.checklist.categoryTodo") },
  ];

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-xl rounded-3xl p-6 max-h-[85vh] flex flex-col">
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center justify-between gap-2 pr-6">
            <div className="flex items-center gap-2 min-w-0">
              <ListTodo className="h-5 w-5 text-primary shrink-0" />
              <DialogTitle className="text-lg font-bold truncate">
                {t("trip.checklistTitle")}
              </DialogTitle>
            </div>
            <Button
              variant="ghost"
              size="sm"
              onClick={resetToPresets}
              className="h-7 px-2 text-micro text-muted-foreground hover:text-foreground gap-1 shrink-0"
              title={t("trip.checklist.resetTooltip")}
            >
              <RotateCcw className="h-3 w-3" />
              <span>{t("trip.resetPresets")}</span>
            </Button>
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <DialogDescription className="text-xs">
              {tripName} · {completedCount}/{items.length} {t("trip.itemsPacked")}{" "}
              ({progressPercent}%)
            </DialogDescription>
            <span className="inline-flex items-center gap-1 rounded-full bg-muted/60 px-2 py-0.5 text-micro text-muted-foreground">
              <HardDrive className="size-3" />
              <span>{t("trip.localDeviceNotice")}</span>
            </span>
          </div>

          {/* Progress bar */}
          <div className="w-full bg-muted rounded-full h-1.5 mt-2 overflow-hidden">
            <div
              className="bg-primary h-full transition-all duration-300 rounded-full"
              style={{ width: `${progressPercent}%` }}
            />
          </div>
        </DialogHeader>

        {/* Scrollable list */}
        <div className="flex-1 overflow-y-auto space-y-5 py-3 pr-1">
          {categories.map((cat) => {
            const catItems = items.filter((it) => it.category === cat.id);
            if (catItems.length === 0) return null;

            return (
              <div key={cat.id} className="space-y-2">
                <h4 className="text-xs font-bold uppercase tracking-wider text-muted-foreground">
                  {cat.label} ({catItems.filter((i) => i.completed).length}/
                  {catItems.length})
                </h4>
                <div className="space-y-1.5">
                  {catItems.map((item) => {
                    const label = item.presetKey
                      ? t(item.presetKey)
                      : item.text;
                    return (
                      <div
                        key={item.id}
                        className={`flex items-center justify-between p-2.5 rounded-xl border transition-all text-xs ${
                          item.completed
                            ? "border-emerald-500/20 bg-emerald-500/5 text-muted-foreground line-through"
                            : "border-border/60 bg-card hover:border-primary/40 text-foreground"
                        }`}
                      >
                        <button
                          type="button"
                          onClick={() => toggleItem(item.id)}
                          className="flex items-center gap-2.5 min-w-0 flex-1 text-left cursor-pointer"
                        >
                          <span
                            className={`flex h-4.5 w-4.5 shrink-0 items-center justify-center rounded-md border ${
                              item.completed
                                ? "bg-primary border-primary text-primary-foreground"
                                : "border-muted-foreground/40"
                            }`}
                          >
                            {item.completed && <Check className="h-3 w-3" />}
                          </span>
                          <span className="truncate">{label}</span>
                        </button>

                        <button
                          type="button"
                          onClick={() => deleteItem(item.id)}
                          aria-label={t("trip.checklist.deleteItem")}
                          className="text-muted-foreground/50 hover:text-destructive p-1 rounded-md transition-colors cursor-pointer"
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>

        {/* Add new item form */}
        <form
          onSubmit={handleAddItem}
          className="pt-3 border-t border-border/60 flex gap-2"
        >
          <Input
            value={newItemText}
            onChange={(e) => setNewItemText(e.target.value)}
            placeholder={t("trip.addChecklistPlaceholder")}
            className="h-9 text-xs flex-1"
          />
          <select
            value={newCategory}
            onChange={(e) =>
              setNewCategory(e.target.value as ChecklistItem["category"])
            }
            className="h-9 rounded-xl border border-input bg-background px-2.5 text-xs text-foreground focus:outline-none focus:ring-1 focus:ring-primary"
          >
            {categories.map((c) => (
              <option key={c.id} value={c.id}>
                {c.label}
              </option>
            ))}
          </select>
          <Button
            type="submit"
            size="sm"
            className="h-9 gap-1 text-xs shrink-0 font-medium"
          >
            <Plus className="h-4 w-4" />
            <span>{t("common.add")}</span>
          </Button>
        </form>
      </DialogContent>
    </Dialog>
  );
}
