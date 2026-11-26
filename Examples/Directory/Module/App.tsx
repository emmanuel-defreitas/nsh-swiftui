import { host, Image, mount, Scroll, signal, Text, View } from "nsh";

type Park = { id: string; name: string; state: string; place: string; note: string; credit: string };
type State = { selected: string; visible: string[]; dark: boolean };
type Args = { pane: string; parks: Park[]; labels: Record<string, string>; initial: State };

function FieldGuide() {
  const args = host.params as Args;
  const state = signal(args.initial);
  host.on<State>("directory.update", next => state.set(next));
  host.post("pane.ready", { pane: args.pane });
  const label = (key: string) => args.labels[key];
  const photo = (park: Park) => "asset:/" + park.id + ".jpg";

  return <View style={{ flex: 1 }}>
    {() => {
      const s = state();
      const text = s.dark ? "#f5f5f7" : "#1d1d1f";
      const secondary = s.dark ? "#aeaeb2" : "#646469";
      const background = s.dark ? "#232325" : "#ffffff";
      const line = s.dark ? "#414145" : "#e5e5e9";
      const parks = args.parks.filter(p => s.visible.includes(p.id));
      if (args.pane === "list") {
        return <Scroll style={{ flex: 1, backgroundColor: background }} contentStyle={{ padding: 12, gap: 4 }}>
          <Text style={{ fontSize: 20, fontWeight: "bold", color: text, marginLeft: 7, marginTop: 7, marginBottom: 10 }}>{label("parks")}</Text>
          {parks.map(p => {
            const active = p.id === s.selected;
            return <View role="button" accessibilityLabel={p.name} onPress={() => host.post("park.selected", { id: p.id })}
              style={{ padding: 8, gap: 11, flexDirection: "row", alignItems: "center", borderRadius: 9,
                backgroundColor: active ? (s.dark ? "#243f58" : "#e4f0fe") : background }}>
              <Image src={photo(p)} style={{ objectFit: "cover", width: 61, height: 51, borderRadius: 6 }} />
              <View style={{ flex: 1, gap: 4 }}>
                <Text style={{ fontSize: 15, fontWeight: 600, color: text }}>{p.name}</Text>
                <Text style={{ fontSize: 12, color: secondary }}>{p.state}</Text>
              </View>
            </View>;
          })}
        </Scroll>;
      }
      const p = parks.find(park => park.id === s.selected);
      if (!p) return <View style={{ flex: 1, alignItems: "center", justifyContent: "center", backgroundColor: background }}>
        <Text style={{ color: secondary }}>{label("empty")}</Text>
      </View>;
      return <Scroll style={{ flex: 1, backgroundColor: background }} contentStyle={{ padding: 26, gap: 7 }}>
        <Text role="header" style={{ fontSize: 32, fontWeight: "bold", color: text }}>{p.name}</Text>
        <Text style={{ fontSize: 15, color: secondary, marginBottom: 10 }}>{p.state}</Text>
        <Image src={photo(p)} style={{ objectFit: "cover", width: "100%", height: 256, borderRadius: 10 }} />
        <View style={{ flexDirection: "row", justifyContent: "space-between", marginBottom: 14 }}>
          <Text style={{ fontSize: 12, fontWeight: 600, color: secondary }}>{p.place}</Text>
          <Text style={{ fontSize: 11, color: secondary }}>{p.credit}</Text>
        </View>
        <View style={{ height: 1, backgroundColor: line, marginBottom: 9 }} />
        <Text role="header" style={{ fontSize: 17, fontWeight: 600, color: text }}>{label("notes")}</Text>
        <Text style={{ fontSize: 15, lineHeight: 22, color: secondary }}>{p.note}</Text>
      </Scroll>;
    }}
  </View>;
}
mount(FieldGuide);
