import { cleanup, host, LayoutAnimation, type JSX, Scroll, signal, Text, View } from "nsh";
import { ResizablePanel, ResizablePanelGroup, type RichEditorSession } from "nsh/base";

export function NoteSplit(props: { editor: RichEditorSession; children?: JSX.Element }) {
  const editor = props.editor;
  const visible = signal(host.params.markdownVisible !== false);
  cleanup(host.on<{ visible: boolean }>("editor.markdownVisible", value => {
    if (visible() === value.visible) return;
    LayoutAnimation.easeInEaseOut();
    visible.set(value.visible);
  }));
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
            <Scroll style={{ flex: 1 }}>
              <Text style={{ userSelect: "text" }} class="font-mono text-sm text-foreground">{markdown()}</Text>
            </Scroll>
          </View>
        </View>
      </ResizablePanel>
    </ResizablePanelGroup>
  );
}
