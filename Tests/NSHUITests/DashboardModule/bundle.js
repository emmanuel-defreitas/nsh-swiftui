import { host, mount } from "nsh";
import { element, setup } from "nsh:rt";

setup(null, null, null, null, JSON.stringify({ id: "local.nsh.metrics-test", name: "Metrics" }));
mount(() => {
  let selection = { id: "" };
  host.on("metric.show", value => { selection = value; });
  host.on("metric.current", request => {
    host.post("metric.current.reply", { id: request.id, value: selection });
  });
  return element("view");
});
