import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { expect, it, vi } from "vitest";
import { useTripExpenses } from "../use-trip-expenses";

const api = vi.hoisted(() => ({getOverview:vi.fn(),listExpenses:vi.fn(),createSettlement:vi.fn()}));
vi.mock("../../services/trip-expenses-api",()=>({tripExpensesApi:api}));

it("retains the settlement idempotency key after uncertain failure and clears it after success",async()=>{
  (globalThis as {IS_REACT_ACT_ENVIRONMENT?:boolean}).IS_REACT_ACT_ENVIRONMENT=true;
  api.getOverview.mockResolvedValue(null);api.listExpenses.mockResolvedValue({items:[]});
  api.createSettlement.mockRejectedValueOnce(new Error("timeout")).mockResolvedValue({id:"settlement"});
  let hook:ReturnType<typeof useTripExpenses>;
  function Harness(){hook=useTripExpenses("trip");return null;}
  const container=document.createElement("div");document.body.appendChild(container);const root=createRoot(container);
  const client=new QueryClient({defaultOptions:{queries:{retry:false},mutations:{retry:false}}});
  try {
    await act(async()=>root.render(<QueryClientProvider client={client}><Harness /></QueryClientProvider>));
    const body={fromParticipantId:"from",toParticipantId:"to",amountMinor:110000};
    await act(async()=>{await expect(hook!.createSettlement({...body,clientRequestId:"first"})).rejects.toThrow("timeout");});
    await act(async()=>{await hook!.createSettlement({...body,clientRequestId:"retry"});});
    expect(api.createSettlement.mock.calls[1][1].clientRequestId).toBe("first");
    await act(async()=>{await hook!.createSettlement({...body,clientRequestId:"new-payment"});});
    expect(api.createSettlement.mock.calls[2][1].clientRequestId).toBe("new-payment");
  } finally {await act(async()=>root.unmount());client.clear();container.remove();}
});
