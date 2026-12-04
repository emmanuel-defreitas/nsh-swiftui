use nsh_base::editor::{editor, Editor, EditorApi, EditorCommand, EditorPosition, EditorSelection};
use nsh_base::{resizable_panel, v_resizable};
use std::time::Duration;
use nsh_core::{element::{LayoutAnimation, Root}, prelude::*};
use serde_json::{json, Map, Value};

#[derive(Clone, PartialEq, Props)]
struct CodeProps {
    source: String,
    language: String,
    cursor: String,
    read_only: bool,
    auto_focus: bool,
    console_visible: bool,
}

pub fn app(params: &Map<String, Value>, capabilities: &str) -> nsh_engine::App {
    let string = |key: &str| params.get(key).and_then(Value::as_str);
    let props = CodeProps {
        source: string("document").unwrap_or_default().into(),
        language: string("language").unwrap_or("rust").into(),
        cursor: string("cursor").unwrap_or_default().into(),
        read_only: params.get("readOnly").and_then(Value::as_bool).unwrap_or(false),
        console_visible: params.get("consoleVisible").and_then(Value::as_bool).unwrap_or(true),
        auto_focus: params.get("autoFocus").and_then(Value::as_bool).unwrap_or(true),
    };
    nsh_engine::App::Rust(Root::new::<CodeNote>(move || props.clone()).capabilities_json(capabilities))
}

fn snapshot(source: &str, selections: &[EditorSelection]) -> Value {
    let cursor: Vec<_> = selections.iter()
        .map(|s| [s.anchor.line, s.anchor.column, s.head.line, s.head.column])
        .collect();
    let mut lines = source.lines().map(str::trim).filter(|s| !s.is_empty());
    json!({
        "document": source,
        "cursor": json!(cursor).to_string(),
        "title": lines.next().unwrap_or_default().chars().take(120).collect::<String>(),
        "preview": lines.next().unwrap_or_default().chars().take(180).collect::<String>()
    })
}

#[component]
fn CodeNote(props: CodeProps) -> impl IntoElement {
    let ed = component_ref::<Editor>();
    let language = signal(SharedString::from(props.language.clone()));
    let source = signal(SharedString::from(props.source.clone()));
    let console_visible = signal(props.console_visible);
    let output = signal(String::new());
    on_host_event("editor.output", move |event| {
        if let Some(message) = event["message"].as_str() { output.set(message.to_owned()); }
    });
    let diagnostic = signal(String::new());
    let save_status = signal(String::from("Opened"));
    effect(move || {
        let input = source.get();
        let format = language.get();
        let task = set_timeout(Duration::from_millis(220), move || {
            diagnostic.set(crate::diagnostics::check(format.as_ref(), input.as_ref()));
        });
        cleanup(move || task.cancel());
    });
    on_host_event("editor.saveStatus", move |event| {
        if let Some(message) = event["message"].as_str() {
            save_status.set(message.to_owned());
        }
    });
    let initial = signal(serde_json::from_str::<Vec<[u32; 4]>>(&props.cursor).ok());
    on_host_event("editor.save", move |request| {
        if let Some(api) = ed.api::<EditorApi>() {
            host_post("editor.snapshot", json!({"id": request["id"], "value": snapshot(&api.value(), &api.selections())}));
        }
    });
    on_host_event("editor.format", move |request| {
        if request["action"] == "console" {
            let show = request["value"] == "show";
            if show != console_visible.get() {
                animate_layout(LayoutAnimation::EASE_IN_EASE_OUT);
                console_visible.set(show);
            }
            return;
        }
        let Some(api) = ed.api::<EditorApi>() else { return };
        match request["action"].as_str() {
            Some("language") => {
                if let Some(name) = request["value"].as_str() {
                    language.set(SharedString::from(name.to_owned()));
                }
            }
            Some("undo") => api.run(EditorCommand::Undo),
            Some("redo") => api.run(EditorCommand::Redo),
            _ => return,
        }
        api.focus();
    });
    host_post("editor.ready", json!({"components":[]}));
    let code = editor()
        .component_ref(&ed)
        .default_value(props.source.clone())
        .language(move || Some(language.get()))
        .auto_focus(props.auto_focus)
        .read_only(props.read_only)
        .on_focus(move || {
            if let (Some(positions), Some(api)) = (initial.get(), ed.api::<EditorApi>()) {
                initial.set(None);
                if !positions.is_empty() {
                    api.set_selections(positions.into_iter()
                        .map(|[anchor_line, anchor_col, head_line, head_col]| {
                            EditorSelection::new(
                                EditorPosition::new(anchor_line, anchor_col),
                                EditorPosition::new(head_line, head_col),
                            )
                        })
                        .collect());
                }
            }
        })
        .on_change(move |value: &SharedString| {
            source.set(value.clone());
            save_status.set("Saving…".to_owned());
            let selections = ed.api::<EditorApi>().map(|api| {
                host_post("editor.history", json!({"undo": api.can_undo(), "redo": api.can_redo()}));
                api.selections()
            }).unwrap_or_default();
            host_post("editor.changed", snapshot(value.as_ref(), &selections));
        })
        .size_full();
    let code_pane = view().size_full().child(code).on_layout(|frame: &Bounds<Points>| {
        host_post("editor.codePane", json!({"height": frame.size.height.0}));
    });
    let console = scroll().accessibility_elements_hidden(move || !console_visible.get()).size_full().app_class("bg-[#f6f6f9] dark:bg-[#16191f]").child(
        view().px_4().py_3().gap_1()
            .child(text("Console output").app_class("text-[#101319] dark:text-[#eeeff1]").font_weight(FontWeight::SEMIBOLD).text_sm())
            .child(text(move || output.get()).app_class("font-mono text-[#101319] dark:text-[#eeeff1]").text_sm())
            .child(text(move || save_status.get()).app_class("text-[#4a840a] dark:text-[#c8f26d]").text_xs())
            .child(text(move || diagnostic.get()).app_class("text-[#3a3d43] dark:text-[#d9dde3]").text_sm()),
    );
    v_resizable().size_full().disabled(move || !console_visible.get())
        .handle_class("h-px bg-[#cacbcd] dark:bg-[#31343a] group-active:bg-[#91b84e]")
        .child(resizable_panel().min_size(px(100.0)).child(code_pane))
        .child(resizable_panel().size(px(112.0))
            .min_size(move || px(if console_visible.get() { 65.0 } else { 0.0 }))
            .max_size(move || (!console_visible.get()).then_some(px(0.0)))
            .child(console))
}
