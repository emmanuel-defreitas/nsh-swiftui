import { cleanup, type JSX, Scroll, signal, Text, View } from "nsh";
import { ResizablePanel, ResizablePanelGroup, type RichEditorSession } from "nsh/base";

export function NoteSplit(props: { editor: RichEditorSession; children?: JSX.Element }) {
  const editor = props.editor;
  const markdown = signal(editor.getMarkdown());
  const refresh = () => markdown.set(editor.getMarkdown());
  cleanup(editor.on("update", refresh));

  return (
    <ResizablePanelGroup axis="vertical" handleAccessibilityLabel="Resize Markdown pane"
      handleClass="bg-border group-hover:bg-primary">
      <ResizablePanel minSize={110}>{props.children}</ResizablePanel>
      <ResizablePanel size={156} minSize={65} fixed>
        <View class="flex-1 bg-muted/30 px-4 py-2">
          <Text class="text-xs font-semibold text-muted-foreground mb-1">Markdown</Text>
          <Scroll style={{ flex: 1 }}>
            <Text style={{ userSelect: "text" }} class="font-mono text-sm text-foreground">{markdown()}</Text>
          </Scroll>
        </View>
      </ResizablePanel>
    </ResizablePanelGroup>
  );
}
