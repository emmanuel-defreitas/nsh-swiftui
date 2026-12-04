import { cleanup, host } from "nsh";
import type { InlinePreview } from "./NoteImage";
import type { RichEditorOptions, RichEditorSession } from "nsh/base";

export function initialState(): RichEditorOptions {
  const { document, cursor } = host.params;
  return {
    editable: host.params.readOnly !== true,
    doc: typeof document === "string" ? JSON.parse(document) : { type: "doc", content: [{ type: "heading", attrs: { level: 1 } }] },
    selection: typeof cursor === "string" ? JSON.parse(cursor) : undefined,
  };
}

export function connectNote(
  editor: RichEditorSession,
  blocks: { id: string; group: string; title: string }[],
  insert: (id: string, imageURL?: string, alt?: string, preview?: InlinePreview) => void,
) {
  const snapshot = () => {
    const end = (editor.resolve(0) as { end: number }).end;
    const lines = editor.textBetween(0, Math.min(end, 500), "\n").split("\n")
      .map(line => line.trim()).filter(Boolean);
    return {
      document: JSON.stringify(editor.doc),
      cursor: JSON.stringify(editor.selection),
      title: (lines.shift() ?? "").slice(0, 120),
      preview: lines.join(" ").slice(0, 180),
    };
  };
  editor.on("update", () => host.post("editor.changed", snapshot()));
  cleanup(host.on<{ id: string }>("editor.exportMarkdown", ({ id }) => {
    host.post("editor.markdown", { id, value: { markdown: editor.getMarkdown() } });
  }));
  cleanup(host.on<{ id: string }>("editor.save", ({ id }) => {
    host.post("editor.snapshot", { id, value: snapshot() });
  }));
  cleanup(host.on<{ id: string; value: { id: string; imageURL?: string; alt?: string; preview?: InlinePreview } }>("editor.insert", ({ id, value }) => {
    insert(value.id, value.imageURL, value.alt, value.preview);
    host.post("editor.inserted", { id, value: {} });
  }));
  host.post("editor.ready", { components: blocks.map(({ id, group, title }) => ({ id, group, title })) });
}
