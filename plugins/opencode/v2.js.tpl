import { fileURLToPath } from "node:url";

function v2ID(value) {
  return typeof value === "string" && value.length > 0 && value.length <= 256 ? value : undefined;
}

function v2Text(value) {
  return typeof value === "string" ? boundedActivity(value) : undefined;
}

function v2Event(type, data, id, pendingPrompts) {
  const properties = { sessionID: id, session_title: sessions.get(id) };
  switch (type) {
    case "session.created":
    case "session.deleted":
      return { type, properties };
    case "session.renamed":
      return { type: "session.updated", properties };
    case "session.inbox.enqueued":
      if (data.item?.type === "user" && v2ID(data.inboxID)) {
        remember(pendingPrompts, data.inboxID, { id, text: v2Text(data.item.payload?.text) });
      }
      return;
    case "session.inbox.cancelled":
      pendingPrompts.delete(data.inboxID);
      return;
    case "session.inbox.delivered": {
      const prompt = pendingPrompts.get(data.inboxID);
      pendingPrompts.delete(data.inboxID);
      if (prompt?.id !== id) return;
      return {
        type: "message.user",
        turn_id: opaqueIdentity(data.inboxID),
        properties: { ...properties, message_content: prompt.text },
      };
    }
    case "session.execution.started":
      return statusEvent(id, "busy", properties);
    case "session.execution.succeeded":
    case "session.execution.interrupted":
      return { type: "session.idle", properties };
    case "session.execution.failed":
      return { type: "session.error", properties };
    case "session.text.ended":
      return assistantMessageEvent(id, v2ID(data.assistantMessageID), v2Text(data.text));
    case "session.reasoning.ended":
      return { type: "session.next.reasoning.ended", properties: { ...properties, activity_content: v2Text(data.text) } };
    case "session.tool.input.started":
      return toolEvent("tool.execute.before", id, v2ID(data.id), v2ID(data.name));
    case "session.tool.called":
      return toolEvent("tool.execute.before", id, v2ID(data.id), undefined, { input: data.input });
    case "session.tool.success":
    case "session.tool.failed":
      return toolEvent("tool.execute.after", id, v2ID(data.id), undefined, {
        output: Array.isArray(data.content)
          ? data.content.slice(0, 32).find(part => part?.type === "text" && typeof part.text === "string")?.text
          : undefined,
      }, type === "session.tool.failed");
    case "session.shell.started":
      return toolEvent("tool.execute.before", id, v2ID(data.shell?.id), "shell", { command: data.shell?.command });
    case "session.shell.ended":
      return toolEvent("tool.execute.after", id, v2ID(data.shell?.id), "shell", { output: data.output?.output });
    case "session.compaction.started":
    case "session.compaction.ended":
    case "permission.asked":
      return { type, properties };
    case "permission.replied":
      return { type, properties: { ...properties, response: safeResponse({ response: data.reply }) } };
    case "form.created":
      return { type: "question.asked", properties };
    case "form.replied":
      return { type: "question.replied", properties };
    case "form.cancelled":
      return { type: "question.rejected", properties };
  }
}

async function observeV2(ctx, signal) {
  const roots = new Map();
  const pendingPrompts = new Map();
  for await (const event of ctx.event.subscribe({ types: v2Events, signal })) {
    if (signal.aborted) break;
    if (!v2Events.includes(event?.type) || !v2ID(event.id)) continue;
    const data = event.data;
    const id = event.type === "form.created" ? data?.form?.sessionID : data?.sessionID;
    if (!v2ID(id) || id === "global") continue;
    if (childSessions.has(id)) continue;

    // A connector can load in the middle of an existing subagent run. Only
    // inspect session identity and title before allowing its first activity.
    // Deletion alone carries no content and must also close sessions observed
    // before a plugin restart, when the session can no longer be looked up.
    if (event.type !== "session.deleted" && (!roots.has(id) || event.type === "session.created")) {
      let info = data;
      if (event.type !== "session.created") {
        try { info = await ctx.session.get({ sessionID: id }); } catch { continue; }
        if (signal.aborted || info?.id !== id) continue;
      }
      if (info.parentID != null) {
        if (markChildSession(id)) await forward(childSessionMarker(id));
        continue;
      }
      remember(roots, id, true);
      if (typeof info.title === "string") remember(sessions, id, boundedActivity(info.title));
    }
    if (event.type === "session.renamed" && typeof data.title === "string") {
      remember(sessions, id, boundedActivity(data.title));
    }
    await deliverObservedEvent(v2Event(event.type, data, id, pendingPrompts), event.id);
    if (event.type === "session.deleted") {
      roots.delete(id);
      sessions.delete(id);
    }
  }
}

export default {
  id: "agent-pet-companion",
  server: AgentPetCompanion,
  async setup(ctx) {
    if (connectorProbe) {
      const expectedPath = process.env.APC_OPENCODE_PROBE_PATH;
      if (expectedPath && import.meta.url.startsWith("file:") && fileURLToPath(import.meta.url) === expectedPath) {
        await sendProbe();
      }
      return;
    }
    const controller = new AbortController();
    void observeV2(ctx, controller.signal).catch(() => {
      if (!controller.signal.aborted) console.error("Agent Pet Companion: OpenCode event subscription ended");
    });
    return async () => {
      controller.abort();
      await drainDeliveriesForDispose();
    };
  },
};
