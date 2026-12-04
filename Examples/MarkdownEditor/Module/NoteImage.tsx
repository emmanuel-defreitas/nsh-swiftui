import { host, Image, signal, Text } from "nsh";
import { RichImage, type RichNodeViewProps } from "nsh/base";

export type InlinePreview = { src: string; width: number; height: number };

function NoteImage(props: RichNodeViewProps, contentWidth: () => number) {
  const attrs = () => props.node.attrs;
  const legacy = host.params.imagePreviews as Record<string, InlinePreview> | undefined;
  const preview = (): InlinePreview | undefined => attrs().preview ?? legacy?.[attrs().src];
  const alt = () => String(attrs().alt || "Image");
  const failed = signal(false);
  const natural = signal({ width: 240, height: 160 });
  const aspectRatio = () => {
    const { width, height } = preview() ?? natural();
    return Math.max(1, width) / Math.max(1, height);
  };
  // Inline attachments need a width in points. A percentage resolves against the attachment itself.
  const width = () => {
    const available = contentWidth();
    const pos = props.getPos();
    if (pos == null) return available;
    const parent = props.editor.resolve(pos) as { depth: number; start: number };
    if (parent.depth <= 1) return available;
    const block = props.editor.nodeRect(parent.start - 1) as { width: number } | null;
    return Math.min(available, block?.width || available);
  };
  function loaded(size: { width: number; height: number }) {
    if (!preview() && size.width > 0 && size.height > 0 &&
        (natural().width !== size.width || natural().height !== size.height)) natural.set(size);
  }
  return <If when={!failed()} else={<Text class="text-muted-foreground">{alt()} (image unavailable)</Text>}>
    <Image src={preview()?.src ?? attrs().src} accessibilityLabel={alt()}
      style={{ width: width(), aspectRatio: aspectRatio(), objectFit: "contain" }}
      onLoad={e => loaded(e.size)} onError={() => failed.set(true)} />
  </If>;
}

export function noteImage(contentWidth: () => number) {
  return RichImage.extend({
    addGlobalAttributes: () => [{ types: ["image"], attributes: { preview: { default: null } } }],
    addNodeView: () => props => NoteImage(props, contentWidth),
  });
}
