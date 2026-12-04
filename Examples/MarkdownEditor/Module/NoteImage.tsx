import { host, Image, signal, Text } from "nsh";
import { RichImage, type RichNodeViewProps } from "nsh/base";

export type InlinePreview = { src: string; width: number; height: number };

function NoteImage(props: RichNodeViewProps) {
  const attrs = () => props.node.attrs;
  const legacy = host.params.imagePreviews as Record<string, InlinePreview> | undefined;
  const preview = (): InlinePreview | undefined => attrs().preview ?? legacy?.[attrs().src];
  const alt = () => String(attrs().alt || "Image");
  const failed = signal(false);
  const natural = signal({ width: 240, height: 160 });
  const size = () => {
    const { width, height } = preview() ?? natural();
    const scale = Math.min(1, 320 / Math.max(width, 1), 240 / Math.max(height, 1));
    return { width: Math.max(1, width * scale), height: Math.max(1, height * scale) };
  };
  return <If when={!failed()} else={<Text class="text-muted-foreground">{alt()} (image unavailable)</Text>}>
    <Image src={preview()?.src ?? attrs().src} accessibilityLabel={alt()}
      style={{ ...size(), objectFit: "contain" }}
      onLoad={e => natural.set(e.size)} onError={() => failed.set(true)} />
  </If>;
}

export const noteImage = RichImage.extend({
  addGlobalAttributes: () => [{ types: ["image"], attributes: { preview: { default: null } } }],
  addNodeView: () => NoteImage,
});
