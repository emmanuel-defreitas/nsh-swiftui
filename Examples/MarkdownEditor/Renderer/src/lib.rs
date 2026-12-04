mod bridge;
mod code_note;
mod canvas_note;
mod diagnostics;

fn application(
    params: &serde_json::Map<String, serde_json::Value>,
    source: String,
    policy: nsh_engine::Policy,
    caps: &str,
) -> nsh_engine::App {
    if let Some(kind @ ("shapeMenu" | "stickyMenu")) = params.get("kind").and_then(|v| v.as_str()) {
        return canvas_note::menu_app(kind == "stickyMenu", caps);
    }
    if params.get("kind").and_then(|v| v.as_str()) == Some("canvas") {
        return canvas_note::app(params, caps);
    }
    if params.get("kind").and_then(|v| v.as_str()) == Some("code") {
        return code_note::app(params, caps);
    }
    nsh_engine::Bundle::source(source).with_policy(policy).into()
}
