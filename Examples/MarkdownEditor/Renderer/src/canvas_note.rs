use nsh_base::{
    ColorChannel, ColorPickerEvent, ColorSpace, color_area, color_field, color_picker,
    color_slider, input,
};
use nsh_core::{
    canvas::{LineCap, LineJoin},
    element::Root,
    prelude::*,
};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

type Drawing = Vec<Item>;
const STICKIES: [(&str, u32); 4] = [
    ("Green", 0xb6dfaa), ("Blue", 0xa9d9f4), ("Pink", 0xf5b6d0), ("Yellow", 0xffe696),
];

/// A bare array of points is the original freehand document format.
#[derive(Clone, PartialEq, Deserialize, Serialize)]
#[serde(untagged)]
enum Item {
    Stroke(Vec<[f32; 2]>),
    Object(Object),
}

#[derive(Clone, PartialEq, Deserialize, Serialize)]
struct Object {
    kind: Kind,
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    fill: u32,
    border: f32,
    // Older text boxes used a transparent background even though they stored fill = 0.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    text_background: bool,
    #[serde(default)]
    text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    bold: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    font_size: Option<u8>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    href: Option<String>,
}

#[derive(Clone, Copy, PartialEq, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
enum Kind {
    Square,
    Rectangle,
    Star,
    Hexagon,
    Circle,
    Diamond,
    NshLogo,
    Sticky,
    Text,
}

impl Object {
    fn paint(&self, mut p: Painter, editing: bool) -> Painter {
        let Self {
            x,
            y,
            width: w,
            height: h,
            ..
        } = *self;
        if self.kind == Kind::NshLogo {
            return self.paint_logo(p);
        }
        let bounds = Bounds::new(
            Point::new(Points(x), Points(y)),
            Size::new(Points(w), Points(h)),
        );
        if self.kind != Kind::Text || self.text_background {
            p = p
                .begin_path()
                .fill_color(rgb(self.fill))
                .stroke_color(rgb(0x405345))
                .line_width(self.border);
            p = match self.kind {
                Kind::Circle => p.ellipse(
                    Point::new(Points(x + w / 2.), Points(y + h / 2.)),
                    Size::new(Points(w / 2.), Points(h / 2.)),
                    Radians(0.),
                    Radians(0.),
                    Radians(std::f32::consts::TAU),
                    false,
                ),
                Kind::Star | Kind::Hexagon => {
                    let star = self.kind == Kind::Star;
                    let count = if star { 10 } else { 6 };
                    for i in 0..count {
                        let angle = std::f32::consts::TAU * i as f32 / count as f32
                            - if star { std::f32::consts::FRAC_PI_2 } else { 0. };
                        let radius = if star && i % 2 == 1 { 0.45 } else { 1. };
                        let px = x + w * (1. + radius * angle.cos()) / 2.;
                        let py = y + h * (1. + radius * angle.sin()) / 2.;
                        p = if i == 0 { p.move_to(px, py) } else { p.line_to(px, py) };
                    }
                    p.close_path()
                }
                Kind::Square => p.rect(bounds),
                Kind::Diamond => p
                    .move_to(x + w / 2., y)
                    .line_to(x + w, y + h / 2.)
                    .line_to(x + w / 2., y + h)
                    .line_to(x, y + h / 2.)
                    .close_path(),
                _ => p.round_rect(
                    bounds,
                    Points(if self.kind == Kind::Sticky { 4. } else { 14. }),
                ),
            }
            .fill();
            if self.border > 0. {
                p = p.stroke();
            }
        }
        if editing {
            return p;
        }
        let ink = self.ink();
        let size = self.text_size();
        let weight = if self.is_bold() { "bold " } else { "" };
        p = p.fill_color(rgb(ink)).font(&format!("{weight}{size}px Helvetica"));
        for (i, line) in self.text.lines().enumerate() {
            let baseline = y + 4. + size + i as f32 * (size + 4.);
            if baseline > y + h {
                break;
            }
            p = p.fill_text_max_width(line, x + 10., baseline, Points((w - 20.).max(1.)));
        }
        p
    }

    // Geometry from the pinned NSH gallery logo, in its original 128-point view box.
    fn paint_logo(&self, p: Painter) -> Painter {
        use std::f32::consts::{PI, TAU};
        let side = self.width.min(self.height);
        let mut p = p
            .save()
            .translate(
                self.x + (self.width - side) / 2.,
                self.y + (self.height - side) / 2.,
            )
            .scale(side / 128., side / 128.)
            .line_cap(LineCap::Round);
        let arch = |p: Painter| {
            p.begin_path()
                .move_to(30., 100.)
                .line_to(30., 58.)
                .arc(64., 58., 34., Radians(PI), Radians(TAU))
                .line_to(98., 100.)
        };
        if self.border > 0. {
            p = arch(p)
                .stroke_color(rgb(0x55800c))
                .line_width(15. + 2. * self.border)
                .stroke();
        }
        p = arch(p)
            .stroke_color(rgb(self.fill))
            .line_width(15.)
            .stroke();
        p.begin_path()
            .arc(64., 76., 11., Radians(0.), Radians(TAU))
            .fill_color(rgb(if dark() { 0xc9ced4 } else { 0x1b1e24 }))
            .fill()
            .begin_path()
            .arc(60.4, 72., 2.1, Radians(0.), Radians(TAU))
            .fill_color(rgb(0xffffff))
            .fill()
            .restore()
    }

    fn text_size(&self) -> f32 {
        self.font_size.unwrap_or(if self.kind == Kind::Text { 19 } else { 15 }) as f32
    }

    fn is_bold(&self) -> bool { self.bold.unwrap_or(self.kind == Kind::Text) }

    fn ink(&self) -> u32 {
        let light = if self.kind == Kind::Text && !self.text_background {
            !dark()
        } else {
            let r = (self.fill >> 16) & 255;
            let g = (self.fill >> 8) & 255;
            let b = self.fill & 255;
            299 * r + 587 * g + 114 * b >= 140000
        };
        if light { 0x223329 } else { 0xf5f6ef }
    }

    fn contains(&self, [x, y]: [f32; 2]) -> bool {
        x >= self.x && y >= self.y && x <= self.x + self.width && y <= self.y + self.height
    }
}

#[derive(Clone, Copy, PartialEq)]
struct Frame {
    x: f32,
    y: f32,
    w: f32,
    h: f32,
}

impl Frame {
    fn corners(self) -> [[f32; 2]; 4] {
        [
            [self.x, self.y],
            [self.x + self.w, self.y],
            [self.x, self.y + self.h],
            [self.x + self.w, self.y + self.h],
        ]
    }

    fn resize(self, corner: usize, [dx, dy]: [f32; 2]) -> Self {
        let left = corner % 2 == 0;
        let top = corner < 2;
        let w = (self.w + if left { -dx } else { dx }).max(24.);
        let h = (self.h + if top { -dy } else { dy }).max(24.);
        Self {
            x: if left { self.x + self.w - w } else { self.x },
            y: if top { self.y + self.h - h } else { self.y },
            w,
            h,
        }
    }

    fn selection(self, mut p: Painter) -> Painter {
        let rect = Bounds::new(
            Point::new(Points(self.x), Points(self.y)),
            Size::new(Points(self.w), Points(self.h)),
        );
        p = p
            .stroke_color(rgb(0x679930))
            .line_width(1.5)
            .stroke_rect(rect);
        for [x, y] in self.corners() {
            p = p
                .fill_color(rgb(0x527d2a))
                .fill_rect(x - 4., y - 4., 8., 8.)
                .fill_color(rgb(0xffffff))
                .fill_rect(x - 2.5, y - 2.5, 5., 5.);
        }
        p
    }
}

impl Item {
    fn frame(&self) -> Option<Frame> {
        match self {
            Self::Object(o) => Some(Frame {
                x: o.x,
                y: o.y,
                w: o.width,
                h: o.height,
            }),
            Self::Stroke(points) => {
                let &[x, y] = points.first()?;
                let (mut left, mut right, mut top, mut bottom) = (x, x, y, y);
                for &[x, y] in points {
                    left = left.min(x);
                    right = right.max(x);
                    top = top.min(y);
                    bottom = bottom.max(y);
                }
                Some(Frame {
                    x: left,
                    y: top,
                    w: (right - left).max(1.),
                    h: (bottom - top).max(1.),
                })
            }
        }
    }

    fn hit(&self, at: [f32; 2]) -> bool {
        match self {
            Self::Object(o) => o.contains(at),
            Self::Stroke(points) => points.iter().enumerate().any(|(i, &[x, y])| {
                let [u, v] = points.get(i + 1).copied().unwrap_or([x, y]);
                let (dx, dy) = (u - x, v - y);
                let t = (((at[0] - x) * dx + (at[1] - y) * dy) / (dx * dx + dy * dy).max(0.001))
                    .clamp(0., 1.);
                (at[0] - x - t * dx).hypot(at[1] - y - t * dy) <= 4.
            }),
        }
    }

    fn transform(&mut self, original: &Self, from: Frame, to: Frame) {
        match (self, original) {
            (Self::Object(o), _) => {
                o.x = to.x;
                o.y = to.y;
                o.width = to.w;
                o.height = to.h;
            }
            (Self::Stroke(points), Self::Stroke(source)) => {
                for (point, [x, y]) in points.iter_mut().zip(source) {
                    *point = [
                        to.x + (x - from.x) * to.w / from.w,
                        to.y + (y - from.y) * to.h / from.h,
                    ];
                }
            }
            _ => {}
        }
    }
}

#[derive(Clone, PartialEq, Props)]
struct CanvasProps {
    document: Option<String>,
    read_only: bool,
}

pub fn app(params: &Map<String, Value>, capabilities: &str) -> nsh_engine::App {
    let props = CanvasProps {
        document: params
            .get("document")
            .and_then(Value::as_str)
            .map(str::to_owned),
        read_only: params
            .get("readOnly")
            .and_then(Value::as_bool)
            .unwrap_or(false),
    };
    nsh_engine::App::Rust(
        Root::new::<CanvasNote>(move || props.clone()).capabilities_json(capabilities),
    )
}

fn snapshot(items: &Drawing) -> Value {
    let title = items
        .iter()
        .find_map(|item| match item {
            Item::Object(o) if o.kind == Kind::Text => o.text.lines().next(),
            _ => None,
        })
        .unwrap_or("Canvas");
    let objects = items.iter().any(|item| matches!(item, Item::Object(_)));
    let preview = match (items.len(), objects) {
        (0, _) => "Blank drawing".into(),
        (1, false) => "1 stroke".into(),
        (n, false) => format!("{n} strokes"),
        (1, true) => "1 item".into(),
        (n, true) => format!("{n} items"),
    };
    json!({"document": json!(items).to_string(), "cursor": "", "title": title, "preview": preview})
}

#[derive(Clone, PartialEq)]
enum Gesture {
    StartInk([f32; 2]),
    Ink,
    Transform {
        index: usize,
        start: [f32; 2],
        frame: Frame,
        corner: Option<usize>,
    },
}

#[component]
fn CanvasNote(props: CanvasProps) -> impl IntoElement {
    let decoded = serde_json::from_str::<Drawing>(props.document.as_deref().unwrap_or("[]"));
    let invalid = decoded.is_err();
    let editable = !invalid && !props.read_only;
    let original = props.document;
    let items = signal(decoded.unwrap_or_default());
    let selected = signal(None::<usize>);
    let editing = signal(None::<usize>);
    let gesture = signal(None::<Gesture>);
    let before = signal(None::<Drawing>);
    let undo = signal(Vec::<Drawing>::new());
    let redo = signal(Vec::<Drawing>::new());
    let size = signal([0f32; 2]);
    let border = signal(2f32);
    let finish = move || {
        gesture.set(None);
        let Some(previous) = before.get() else { return };
        before.set(None);
        if previous == items.get() {
            return;
        }
        undo.update(|h| {
            if h.len() == 40 {
                h.remove(0);
            }
            h.push(previous);
        });
        redo.set(vec![]);
        host_post("editor.changed", snapshot(&items.get()));
    };
    let fill_state = computed(move || {
        selected.get().and_then(|i| match items.get().get(i) {
            Some(Item::Object(o)) => Some(o.fill),
            _ => None,
        })
    });
    let selection_state = computed(move || selected.get().and_then(|i| items.with(|doc| {
        Some(match doc.get(i)? {
            Item::Stroke(_) => json!({"kind":"stroke"}),
            Item::Object(o) => json!({
                "kind": match o.kind { Kind::Text => "text", Kind::Sticky => "sticky", _ => "shape" },
                "rgb": o.fill, "bold": o.is_bold(), "fontSize": o.text_size() as u8, "border": o.border
            }),
        })
    })));
    effect(move || host_post("editor.canvasSelection", selection_state.get().unwrap_or_else(|| json!({}))));
    let history_state = computed(move || (
        undo.with(|stack| !stack.is_empty()) || before.with(Option::is_some),
        redo.with(|stack| !stack.is_empty()) && before.with(Option::is_none),
    ));
    effect(move || {
        let (undo, redo) = history_state.get();
        host_post("editor.history", json!({"undo": undo, "redo": redo}));
    });
    let picker_open = signal(false);
    let apply_fill = move |color: u32| {
        if let Some(index) = selected.get() {
            if before.with(Option::is_none) {
                before.set(Some(items.get()));
            }
            items.update(|doc| {
                if let Some(Item::Object(o)) = doc.get_mut(index) {
                    o.fill = color;
                    o.text_background = o.kind == Kind::Text;
                }
            });
        }
    };
    on_host_event("editor.save", move |request| {
        let mut value = snapshot(&items.get());
        if invalid {
            value["document"] = json!(original);
            value["preview"] = json!("Drawing could not be read");
        }
        host_post(
            "editor.snapshot",
            json!({"id": request["id"], "value": value}),
        );
    });
    on_host_event("editor.format", move |request| {
        if !editable {
            return;
        }
        editing.set(None);
        finish();
        let action = request["action"].as_str().unwrap_or("");
        let value = request["value"].as_str().unwrap_or("");
        if action != "picker" {
            picker_open.set(false);
        }
        match action {
            "undo" | "redo" => {
                let (from, to) = if action == "undo" {
                    (undo, redo)
                } else {
                    (redo, undo)
                };
                let mut previous = None;
                from.update(|h| previous = h.pop());
                if let Some(doc) = previous {
                    to.update(|h| h.push(items.get()));
                    items.set(doc);
                    selected.set(None);
                    host_post("editor.changed", snapshot(&items.get()));
                }
            }
            "fill" => {
                let Some(color) = u32::from_str_radix(value, 16)
                    .ok()
                    .filter(|c| *c <= 0xffffff)
                else {
                    return;
                };
                apply_fill(color);
                finish();
            }
            "picker" => picker_open.set(fill_state.get().is_some() && !picker_open.get()),
            "border" => {
                let width = match value {
                    "none" => 0.,
                    "thin" => 2.,
                    "thick" => 5.,
                    _ => return,
                };
                border.set(width);
                if let Some(index) = selected.get() {
                    before.set(Some(items.get()));
                    items.update(|doc| {
                        if let Some(Item::Object(o)) = doc.get_mut(index) {
                            o.border = width;
                        }
                    });
                    finish();
                }
            }
            "deselect" => selected.set(None),
            "remove" => {
                if let Some(i) = selected.get() {
                    before.set(Some(items.get()));
                    selected.set(None);
                    items.update(|doc| { doc.remove(i); });
                    finish();
                }
            }
            "editText" | "bold" | "fontSize" => {
                let Some(i) = selected.get() else { return };
                if !items.with(|doc| matches!(doc.get(i), Some(Item::Object(o)) if matches!(o.kind, Kind::Sticky | Kind::Text))) { return }
                if action == "editText" {
                    editing.set(Some(i));
                    return;
                }
                before.set(Some(items.get()));
                items.update(|doc| {
                    if let Item::Object(o) = &mut doc[i] {
                        if action == "bold" { o.bold = Some(!o.is_bold()); }
                        else if let Ok(n @ 10..=64) = value.parse() { o.font_size = Some(n); }
                    }
                });
                finish();
            }
            "shape" | "sticky" | "stickyColor" | "text" => {
                let (kind, w, h, fill) = match (action, value) {
                    ("shape", "square") => (Kind::Square, 96., 96., 0x74c5eb),
                    ("shape", "star") => (Kind::Star, 110., 110., 0xffd880),
                    ("shape", "hexagon") => (Kind::Hexagon, 116., 100., 0xceb7f4),
                    ("stickyColor", color) => {
                        let Some((_, fill)) = STICKIES.iter().find(|(name, _)| *name == color) else { return };
                        (Kind::Sticky, 172., 112., *fill)
                    }
                    ("shape", "rectangle") => (Kind::Rectangle, 146., 92., 0x74c5eb),
                    ("shape", "circle") => (Kind::Circle, 98., 98., 0xb6d987),
                    ("shape", "diamond") => (Kind::Diamond, 120., 90., 0xceb7f4),
                    ("sticky", _) => (Kind::Sticky, 172., 112., 0xffe696),
                    ("text", _) => (Kind::Text, 220., 54., 0),
                    _ => return,
                };
                let shift = (items.get().len() % 5) as f32 * 16.;
                let [width, height] = size.get();
                let x = ((width - w) / 2. + shift).clamp(4., (width - w - 8.).max(4.));
                let y = ((height - h) / 2. + shift).clamp(4., (height - h - 8.).max(4.));
                let text = if action == "shape" || action == "stickyColor" {
                    String::new()
                } else {
                    value.to_owned()
                };
                before.set(Some(items.get()));
                items.update(|doc| {
                    doc.push(Item::Object(Object {
                        kind,
                        x,
                        y,
                        width: w,
                        height: h,
                        fill,
                        border: border.get(),
                        bold: None,
                        font_size: None,
                        text_background: false,
                        text,
                        href: None,
                    }))
                });
                let index = items.get().len() - 1;
                selected.set(Some(index));
                finish();
                if matches!(kind, Kind::Sticky | Kind::Text) && (value.is_empty() || action == "stickyColor") {
                    editing.set(Some(index));
                }
            }
            _ => {}
        }
    });
    host_post("editor.ready", json!({"components":[]}));
    let surface = canvas(move || {
        let [w, h] = size.get();
        let mut p = Painter::new().fill_color(rgb(if dark() { 0x454851 } else { 0xd2d5d8 }));
        for y in (12..h as usize).step_by(24) {
            for x in (12..w as usize).step_by(24) {
                p = p.fill_rect(x as f32, y as f32, 1.5, 1.5);
            }
        }
        for (i, item) in items.get().iter().enumerate() {
            match item {
                Item::Object(o) => p = o.paint(p, editing.get() == Some(i)),
                Item::Stroke(line) => {
                    if let Some(([x, y], rest)) = line.split_first() {
                        p = p
                            .stroke_color(rgb(0x629236))
                            .line_width(3.)
                            .line_cap(LineCap::Round)
                            .line_join(LineJoin::Round)
                            .begin_path()
                            .move_to(*x, *y);
                        if rest.is_empty() {
                            p = p.line_to(*x + 0.01, *y);
                        }
                        for [x, y] in rest {
                            p = p.line_to(*x, *y);
                        }
                        p = p.stroke();
                    }
                }
            }
        }
        if let Some(frame) = selected
            .get()
            .and_then(|i| items.get().get(i).and_then(Item::frame))
        {
            p = frame.selection(p);
        }
        p
    })
    .size_full()
    .label("Drawing canvas");
    let surface = surface
        .claim_touches(TouchClaim::on_start().ask(move |r: &ClaimRequest| {
            if editable {
                r.claim();
            }
        }))
        .keep_touches(true)
        .on_responder_grant(move |e: &ResponderEvent| {
            if !editable {
                return;
            }
            let at = [e.location.x.0, e.location.y.0];
            picker_open.set(false);
            editing.set(None);
            finish();
            let doc = items.get();
            let handle = selected.get().and_then(|i| {
                let frame = doc.get(i)?.frame()?;
                let corner = frame
                    .corners()
                    .iter()
                    .position(|p| (at[0] - p[0]).abs() <= 7. && (at[1] - p[1]).abs() <= 7.)?;
                Some((i, Some(corner)))
            });
            let hit =
                handle.or_else(|| doc.iter().rposition(|item| item.hit(at)).map(|i| (i, None)));
            before.set(Some(doc.clone()));
            let was_selected = selected.get().is_some();
            selected.set(hit.map(|(i, _)| i));
            if let Some((index, corner)) = hit {
                if let Some(frame) = doc[index].frame() {
                    gesture.set(Some(Gesture::Transform {
                        index,
                        start: at,
                        frame,
                        corner,
                    }));
                }
            } else if was_selected {
                gesture.set(Some(Gesture::StartInk(at)));
            } else {
                gesture.set(Some(Gesture::Ink));
                items.update(|doc| doc.push(Item::Stroke(vec![at])));
            }
        })
        .on_responder_move(move |e: &ResponderEvent| {
            let [x, y] = [e.location.x.0, e.location.y.0];
            items.update(|doc| match gesture.get() {
                Some(Gesture::Transform {
                    index,
                    start,
                    frame,
                    corner,
                }) => {
                    let [w, h] = size.get();
                    let (dx, dy) = (x.clamp(0., w) - start[0], y.clamp(0., h) - start[1]);
                    let to = if let Some(corner) = corner {
                        frame.resize(corner, [dx, dy])
                    } else {
                        Frame {
                            x: (frame.x + dx).clamp(0., (w - frame.w).max(0.)),
                            y: (frame.y + dy).clamp(0., (h - frame.h).max(0.)),
                            ..frame
                        }
                    };
                    before.with(|saved| {
                        if let Some(original) = saved.as_ref().and_then(|items| items.get(index)) {
                            doc[index].transform(original, frame, to);
                        }
                    });
                }
                Some(Gesture::StartInk(start)) => {
                    if (x - start[0]).hypot(y - start[1]) > 2. {
                        doc.push(Item::Stroke(vec![start, [x, y]]));
                        gesture.set(Some(Gesture::Ink));
                    }
                }
                Some(Gesture::Ink) => {
                    if let Some(Item::Stroke(line)) = doc.last_mut() {
                        line.push([x, y]);
                    }
                }
                None => {}
            });
        })
        .on_press_down(move |e: &PressEvent| {
            if e.clicks != 2 {
                return;
            }
            let at = [e.position.x.0, e.position.y.0];
            let index = items.get().iter().rposition(|item| item.hit(at));
            if let Some(i) = index
                && let Some(Item::Object(o)) = items.get().get(i)
            {
                if let Some(href) = &o.href {
                    host_post("editor.openLink", json!({"href": href}));
                    return;
                }
                if !editable || !matches!(o.kind, Kind::Sticky | Kind::Text) {
                    return;
                }
                finish();
                selected.set(Some(i));
                editing.set(Some(i));
            }
        })
        .on_responder_release(move |_: &ResponderEvent| finish())
        .on_responder_terminate(move |_: &ResponderEvent| finish());
    view()
        .size_full()
        .app_class("bg-[#ffffff] dark:bg-[#1f2228]")
        .child(surface)
        .child(when(
            move || editing.get().is_some(),
            move || {
                let i = editing.get().expect("mounted for an editing object");
                let doc = items.get();
                let Item::Object(o) = &doc[i] else {
                    unreachable!()
                };
                input()
                    .absolute()
                    .left(px(o.x + 8.))
                    .top(px(o.y + 4.))
                    .w(px((o.width - 16.).max(8.)))
                    .h(px((o.height - 8.).max(12.)))
                    .p_0()
                    .border(px(0.))
                    .bg(AdaptiveColor::TRANSPARENT)
                    .text_color(rgb(o.ink()))
                    .text_size(px(o.text_size()))
                    .font_weight(if o.is_bold() { FontWeight::BOLD } else { FontWeight::NORMAL })
                    .label("Canvas text")
                    .multiline(true)
                    .auto_focus(true)
                    .select_text_on_focus(true)
                    .default_value(o.text.clone())
                    .on_change(move |text: &str| {
                        if editing.get() != Some(i) {
                            return;
                        }
                        if before.with(Option::is_none) {
                            before.set(Some(items.get()));
                        }
                        items.update(|doc| {
                            if let Some(Item::Object(o)) = doc.get_mut(i) {
                                text.clone_into(&mut o.text);
                            }
                        });
                        host_post("editor.changed", snapshot(&items.get()));
                    })
                    .on_key_down(move |e: &nsh_core::keyboard::KeyEvent| {
                        if e.key.as_ref() == "Escape" && editing.get() == Some(i) {
                            editing.set(None);
                            finish();
                        }
                    })
                    .on_blur(move || {
                        if editing.get() == Some(i) {
                            editing.set(None);
                            finish();
                        }
                    })
            },
        ))
        .child(when(
            move || picker_open.get() && fill_state.get().is_some(),
            move || {
                view()
                    .absolute()
                    .top(px(10.))
                    .right(px(14.))
                    .p_3()
                    .app_class("rounded-xl border border-[#bbc0c8] bg-[#f6f6f9] dark:border-[#4a4e58] dark:bg-[#292d34]")
                    .child(
                        color_picker()
                            .value(move || fill_state.get().map(|n| rgb(n).to_hsla()))
                            .on_change(move |event: &ColorPickerEvent| {
                                if let ColorPickerEvent::Change(color, _) = event {
                                    apply_fill(u32::from(nsh_core::color::Rgba::from(*color)) >> 8);
                                }
                            })
                            .on_change_end(move |_: &ColorPickerEvent| finish())
                            .child(
                                color_area()
                                    .accessibility_label("Saturation and brightness")
                                    .w(px(212.))
                                    .h(px(104.))
                                    .thumb_class("rounded-full border-2 border-white bg-[#394352]")
                                    .thumb_style(|s| s.size(px(12.))),
                            )
                            .child(
                                color_slider()
                                    .color_space(ColorSpace::Hsb)
                                    .channel(ColorChannel::Hue)
                                    .accessibility_label("Hue")
                                    .w(px(212.))
                                    .h(px(24.))
                                    .justify_center()
                                    .track_style(|s| s.h(px(10.)))
                                    .thumb_class("rounded-full border-2 border-white bg-[#394352]")
                                    .thumb_style(|s| s.size(px(12.))),
                            )
                            .child(
                                color_field()
                                    .accessibility_label("Hex color")
                                    .app_class("rounded-md px-2 font-mono text-[#101319] bg-white dark:text-[#eeeff1] dark:bg-[#191c21]")
                                    .w(px(212.))
                                    .h(px(28.)),
                            ),
                    )
            },
        ))
        .on_layout(move |frame: &Bounds<Points>| {
            size.set([frame.size.width.0, frame.size.height.0]);
            host_post("editor.codePane", json!({"height": frame.size.height.0}));
        })
}

#[derive(Clone, PartialEq, Props)]
struct ToolMenuProps { sticky: bool }

pub fn menu_app(sticky: bool, caps: &str) -> nsh_engine::App {
    nsh_engine::App::Rust(Root::new::<ToolMenu>(move || ToolMenuProps { sticky }).capabilities_json(caps))
}

#[component]
fn ToolMenu(props: ToolMenuProps) -> impl IntoElement {
    let mut list = view().size_full().p_1();
    let shapes = [
        ("Square", Kind::Square), ("Circle", Kind::Circle), ("Rectangle", Kind::Rectangle),
        ("Star", Kind::Star), ("Hexagon", Kind::Hexagon), ("Diamond", Kind::Diamond),
    ];
    let row = |name: &'static str, kind: Kind, fill: u32| {
        let action = if props.sticky { "stickyColor" } else { "shape" };
        let wide = matches!(kind, Kind::Rectangle | Kind::Sticky);
        let preview = Object {
            kind, x: if wide { 2. } else { 5. }, y: if wide { 6. } else { 3. },
            width: if wide { 24. } else { 18. }, height: if wide { 14. } else { 18. },
            fill, border: 1., text_background: false, text: String::new(),
            href: None, bold: None, font_size: None,
        };
        nsh_base::button().accessibility_label(name)
            .app_class("flex-row items-center gap-2 px-2 h-8 rounded-md hover:bg-primary/15 focus-visible:bg-primary/15")
            .child(canvas(move || preview.paint(Painter::new(), false)).w(px(28.)).h(px(24.)))
            .child(text(name).app_class("text-sm text-[#17201c] dark:text-[#f2f2f3]"))
            .on_press(move || {
                let value = if action == "shape" { name.to_lowercase() } else { name.to_owned() };
                host_post("editor.canvasTool", json!({"action":action,"value":value}));
            })
    };
    if props.sticky {
        for (name, fill) in STICKIES { list = list.child(row(name, Kind::Sticky, fill)); }
    } else {
        for (name, kind) in shapes { list = list.child(row(name, kind, 0x96baaa)); }
    }
    list
}
