import { cleanup, host, type JSX, Scroll, signal, Text, View } from "nsh";
import { ResizablePanel, ResizablePanelGroup, type RichEditorSession } from "nsh/base";

export function NoteSplit(props: { editor: RichEditorSession; children?: JSX.Element }) {
  const editor = props.editor;
  const visible = signal(host.params.markdownVisible !== false);
  cleanup(host.on<{ visible: boolean }>("editor.markdownVisible", value => visible.set(value.visible)));
  const markdown = signal(editor.getMarkdown());
  const refresh = () => markdown.set(editor.getMarkdown());
  cleanup(editor.on("update", refresh));

  return (
    <ResizablePanelGroup axis="horizontal" handleAccessibilityLabel="Resize Markdown pane"
      handleClass="h-full w-px bg-border group-hover:bg-primary">
      <ResizablePanel size={520} minSize={200}>{props.children}</ResizablePanel>
      <ResizablePanel visible={visible()} size={480} minSize={140}>
        <View class="flex-1 bg-muted/30 px-4 pt-4 pb-2">
          <Text class="text-xs font-semibold text-muted-foreground mb-1">Markdown</Text>
          <Scroll style={{ flex: 1 }}>
            <Text style={{ userSelect: "text" }} class="font-mono text-sm text-foreground">{markdown()}</Text>
          </Scroll>
        </View>
      </ResizablePanel>
    </ResizablePanelGroup>
  );
}
