import { host, mount, View } from "nsh";
import { Photos } from "./demos/Photos";
import { BlockEditorDemo } from "./demos/BlockEditorDemo";
import { colors } from "./ui";

function GalleryPane() {
  return <View style={{ flex: 1, backgroundColor: colors.background }}>
    {host.params.page === "photos" ? <Photos /> : <BlockEditorDemo />}
  </View>;
}
mount(GalleryPane);
