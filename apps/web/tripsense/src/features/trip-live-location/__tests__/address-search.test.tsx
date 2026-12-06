// @vitest-environment jsdom
import * as React from "react";
import { createRoot, type Root } from "react-dom/client";
import { act } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

vi.mock("@/i18n", () => ({
  useTranslation: () => ({
    locale: "en",
    t: (key: string, params?: Record<string, string | number>) =>
      params ? `${key}:${JSON.stringify(params)}` : key,
  }),
}));

type Suggestion = { placeId: string; title: string; address: string };
const state = {
  settled: "",
  data: [] as Suggestion[],
  isFetching: false,
  isError: false,
};
const mutate = vi.fn();
const resolveState = { isPending: false, isError: false };

vi.mock("../hooks/use-live-location", () => ({
  useAddressSuggestions: () => ({
    settled: state.settled,
    query: { data: state.data, isFetching: state.isFetching, isError: state.isError },
  }),
  useResolveAddress: () => ({ mutate, ...resolveState }),
}));

import { AddressSearch } from "../components/address-search";

let host: HTMLDivElement;
let root: Root;
const onSelect = vi.fn();

function render() {
  act(() => {
    root.render(<AddressSearch near={null} onSelect={onSelect} />);
  });
}

function type(value: string) {
  const input = host.querySelector("input") as HTMLInputElement;
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value")!.set!;
  act(() => {
    setter.call(input, value);
    input.dispatchEvent(new Event("input", { bubbles: true }));
  });
}

beforeEach(() => {
  host = document.createElement("div");
  document.body.appendChild(host);
  root = createRoot(host);
  state.settled = "";
  state.data = [];
  state.isFetching = false;
  state.isError = false;
  resolveState.isPending = false;
  resolveState.isError = false;
  mutate.mockReset();
  onSelect.mockReset();
});

afterEach(() => {
  act(() => root.unmount());
  host.remove();
});

const SUGGESTIONS: Suggestion[] = [
  { placeId: "1:a", title: "54 Đường Nguyễn Lương Bằng", address: "54 Đường Nguyễn Lương Bằng, Đà Nẵng" },
  { placeId: "1:b", title: "56 Đường Nguyễn Lương Bằng", address: "56 Đường Nguyễn Lương Bằng, Đà Nẵng" },
];

describe("AddressSearch", () => {
  it("shows the box with its label and placeholder and no panel at first", () => {
    render();
    expect(host.querySelector("input")?.getAttribute("placeholder")).toBe(
      "trip.liveLocation.search.placeholder",
    );
    expect(host.textContent).toContain("trip.liveLocation.search.label");
    expect(host.querySelector("[role=listbox]")).toBeNull();
  });

  it("asks for three characters before searching", () => {
    render();
    type("ab");
    expect(host.textContent).toContain("trip.liveLocation.search.hint");
  });

  it("lists the results with the address under each title", () => {
    state.settled = "nguyễn lương bằng";
    state.data = SUGGESTIONS;
    render();
    type("nguyễn lương bằng");
    const options = host.querySelectorAll("[role=option]");
    expect(options).toHaveLength(2);
    expect(options[0].textContent).toContain("54 Đường Nguyễn Lương Bằng");
    expect(options[0].textContent).toContain("Đà Nẵng");
  });

  it("looks up the chosen address and hands over its exact point", () => {
    state.settled = "nguyễn lương bằng";
    state.data = SUGGESTIONS;
    render();
    type("nguyễn lương bằng");
    const first = host.querySelectorAll("[role=option]")[0];
    act(() => {
      first.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, cancelable: true }));
    });
    expect(mutate).toHaveBeenCalledTimes(1);
    expect(mutate.mock.calls[0][0]).toBe("1:a");

    const resolved = { ...SUGGESTIONS[0], lat: 16.07358, lng: 108.15013 };
    act(() => {
      (mutate.mock.calls[0][1] as { onSuccess: (a: typeof resolved) => void }).onSuccess(resolved);
    });
    expect(onSelect).toHaveBeenCalledWith(resolved);
    expect((host.querySelector("input") as HTMLInputElement).value).toBe(
      "54 Đường Nguyễn Lương Bằng",
    );
    expect(host.querySelector("[role=listbox]")).toBeNull();
  });

  it("moves with the arrow keys and chooses with Enter", () => {
    state.settled = "nguyễn lương bằng";
    state.data = SUGGESTIONS;
    render();
    type("nguyễn lương bằng");
    const input = host.querySelector("input") as HTMLInputElement;
    act(() => {
      input.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowDown", bubbles: true }));
    });
    act(() => {
      input.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }));
    });
    expect(mutate.mock.calls[0][0]).toBe("1:b");
  });

  it("says plainly when nothing matches, and never shows a server message when it fails", () => {
    state.settled = "zzzzzz";
    state.data = [];
    render();
    type("zzzzzz");
    expect(host.textContent).toContain("trip.liveLocation.search.empty");

    state.isError = true;
    render();
    type("zzzzzzz");
    expect(host.textContent).toContain("trip.liveLocation.search.error");
    expect(host.textContent).not.toMatch(/503|MAPVINA|Exception/i);
  });

  it("reports a failed lookup of the chosen address without technical detail", () => {
    state.settled = "nguyễn lương bằng";
    state.data = SUGGESTIONS;
    resolveState.isError = true;
    render();
    type("nguyễn lương bằng");
    state.data = [];
    render();
    expect(host.textContent).toContain("trip.liveLocation.search.resolveError");
  });

  it("clears the box", () => {
    render();
    type("chợ hàn");
    const clear = host.querySelector("button[aria-label='trip.liveLocation.search.clear']") as HTMLButtonElement;
    act(() => clear.click());
    expect((host.querySelector("input") as HTMLInputElement).value).toBe("");
  });
});
