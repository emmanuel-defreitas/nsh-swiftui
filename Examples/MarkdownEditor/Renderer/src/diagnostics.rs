use tree_sitter::Parser;

/// Reports the first syntax problem in the current buffer, without running the program.
pub fn check(language: &str, source: &str) -> String {
    if source.len() > 512 * 1024 {
        return "Syntax check paused for documents over 512 KiB.".into();
    }
    if source.trim().is_empty() {
        return "Waiting for source.".into();
    }
    if language == "json" {
        return match serde_json::from_str::<serde_json::Value>(source) {
            Ok(_) => "No syntax errors.".into(),
            Err(error) => error.to_string(),
        };
    }
    let grammar = match language {
        "rust" => tree_sitter_rust::LANGUAGE,
        "swift" => tree_sitter_swift::LANGUAGE,
        "python" => tree_sitter_python::LANGUAGE,
        "javascript" => tree_sitter_javascript::LANGUAGE,
        _ => return "Syntax diagnostics unavailable for this format.".into(),
    };
    let mut parser = Parser::new();
    if parser.set_language(&grammar.into()).is_err() {
        return "Could not load the syntax grammar.".into();
    }
    let Some(tree) = parser.parse(source, None) else {
        return "Syntax check interrupted.".into();
    };
    let mut node = tree.root_node();
    if !node.has_error() {
        return "No syntax errors.".into();
    }
    while !node.is_missing() {
        let mut cursor = node.walk();
        let child = node.children(&mut cursor).find(|child| child.has_error());
        match child {
            Some(child) => node = child,
            None => break,
        }
    }
    let line = node.start_position().row + 1;
    let prefix = &source[..node.start_byte()];
    let column = prefix.rsplit('\n').next().unwrap_or_default().chars().count() + 1;
    if node.is_missing() {
        format!("Line {line}, column {column} · Expected {}.", node.kind())
    } else {
        format!("Line {line}, column {column} · Unexpected syntax.")
    }
}

#[cfg(test)]
mod tests {
    use super::check;

    #[test]
    fn diagnoses_and_recovers_in_each_file_format() {
        for (language, invalid, valid) in [
            ("rust", "fn main( {", "fn main() {}"),
            ("swift", "func hello( {", "func hello() {}"),
            ("python", "def f(:", "def f():\n    pass"),
            ("javascript", "function f( {", "function f() {}"),
            ("json", "{\"value\":}", "{\"value\":42}"),
        ] {
            let issue = check(language, invalid);
            assert!(issue.to_lowercase().contains("line"), "{language}: {issue}");
            assert_eq!(check(language, valid), "No syntax errors.", "{language}");
        }
    }
}
