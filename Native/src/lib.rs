mod bridge;

fn application(
    _: &serde_json::Map<String, serde_json::Value>,
    source: String,
    policy: nsh_engine::Policy,
    _: &str,
) -> nsh_engine::App {
    nsh_engine::Bundle::source(source).with_policy(policy).into()
}
