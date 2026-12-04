import { cleanup, host, LayoutAnimation, type JSX, type ScrollRef, Scroll, signal, Text, View } from "nsh";
import { ResizablePanel, ResizablePanelGroup, type RichEditorRef, type RichEditorSession } from "nsh/base";

// Added by the Notes runtime's pinned RichEditor adapter.
declare module "nsh/base" {
  interface RichEditorProps { onViewportScroll?: (event: { offset: number; extent: number }) => void }
  interface RichEditorRef { scrollToY(y: number): void }
}

export function noteScroll() {
  let rich: RichEditorRef | undefined;
  let source: ScrollRef | undefined;
  let active: "rich" | "source" = "rich";
  let visible = true;
  const state = {
    rich: { offset: 0, extent: 0, target: -1 },
    source: { offset: 0, extent: 0, target: -1 },
  };
  function align() {
    if (!visible) return;
    const from = state[active];
    const other = active === "rich" ? "source" : "rich";
    const to = state[other];
    if (from.extent <= 0 || to.extent <= 0) return;
    const target = Math.round(to.extent * Math.min(1, Math.max(0, from.offset / from.extent)));
    if (Math.abs(to.offset - target) < 1 || target === to.target) return;
    to.target = target;
    if (other === "rich") rich?.scrollToY(target);
    else source?.scrollTo({ y: target, animated: false });
  }
  function update(side: typeof active, y: number, extent: number) {
    const pane = state[side];
    const resized = Math.abs(extent - pane.extent) >= 1;
    const moved = Math.abs(y - pane.offset) >= 1;
    const echo = pane.target >= 0 && Math.abs(y - pane.target) <= 1;
    pane.offset = y;
    pane.extent = Math.max(0, extent);
    if (echo) pane.target = -1;
    else if (moved && !resized) {
      active = side;
      pane.target = -1;
    }
    if (moved || resized) align();
  }
  return {
    editor: {
      ref: (ref: RichEditorRef) => { rich = ref; },
      onViewportScroll: (e: {offset: number; extent: number}) => update("rich", e.offset, e.extent),
    },
    sourceRef: (ref: ScrollRef) => { source = ref; },
    sourceScroll: (offset: number, extent: number) => update("source", offset, extent),
    show: (show: boolean) => { visible = show; active = "rich"; align(); },
  };
}

export function NoteSplit(props: { editor: RichEditorSession; sync: ReturnType<typeof noteScroll>; children?: JSX.Element }) {
  const editor = props.editor;
  const visible = signal(host.params.markdownVisible !== false);
  props.sync.show(visible());
  cleanup(host.on<{ visible: boolean }>("editor.markdownVisible", value => {
    if (visible() === value.visible) return;
    LayoutAnimation.easeInEaseOut();
    visible.set(value.visible);
    props.sync.show(value.visible);
  }));
  let viewportHeight = 0;
  let contentHeight = 0;
  let sourceOffset = 0;
  const measure = () => props.sync.sourceScroll(sourceOffset, Math.max(0, contentHeight - viewportHeight));
  const markdown = signal(editor.getMarkdown());
  const refresh = () => markdown.set(editor.getMarkdown());
  cleanup(editor.on("update", refresh));

  return (
    <ResizablePanelGroup axis="horizontal" disabled={!visible()} handleAccessibilityLabel="Resize Markdown pane"
      handleClass="h-full w-px bg-border group-hover:bg-primary">
      <ResizablePanel size={520} minSize={200}>{props.children}</ResizablePanel>
      <ResizablePanel size={480} minSize={visible() ? 140 : 0} maxSize={visible() ? undefined : 0}>
        <View accessibilityElementsHidden={!visible()} class="flex-1 overflow-hidden bg-muted/30">
          <View class="flex-1 px-4 pt-4 pb-2">
            <Text class="text-xs font-semibold text-muted-foreground mb-1">Markdown</Text>
            <Scroll ref={props.sync.sourceRef} style={{ flex: 1 }}
              onLayout={e => { viewportHeight = e.bounds.size.height; measure(); }}
              onScroll={e => {
                sourceOffset = e.offset.y;
                viewportHeight = e.size.height;
                contentHeight = e.contentSize.height;
                measure();
              }}>
              <Text onLayout={e => { contentHeight = e.bounds.size.height; measure(); }} style={{ userSelect: "text" }} class="font-mono text-sm text-foreground">{markdown()}</Text>
            </Scroll>
          </View>
        </View>
      </ResizablePanel>
    </ResizablePanelGroup>
  );
}
