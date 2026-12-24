//! Minimal zero-dependency JSON builder for state.json and WebUI/App IPC.

pub fn esc(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out
}

pub struct JsonObj {
    buf: String,
    first: bool,
}

impl JsonObj {
    pub fn new() -> Self {
        Self { buf: String::from("{"), first: true }
    }

    fn sep(&mut self) {
        if !self.first {
            self.buf.push(',');
        }
        self.first = false;
    }

    pub fn str(&mut self, k: &str, v: &str) {
        self.sep();
        self.buf.push('"');
        self.buf.push_str(&esc(k));
        self.buf.push_str("\":\"");
        self.buf.push_str(&esc(v));
        self.buf.push('"');
    }

    pub fn int(&mut self, k: &str, v: i64) {
        self.sep();
        self.buf.push('"');
        self.buf.push_str(&esc(k));
        self.buf.push_str("\":");
        self.buf.push_str(&v.to_string());
    }

    pub fn uint(&mut self, k: &str, v: u64) {
        self.sep();
        self.buf.push('"');
        self.buf.push_str(&esc(k));
        self.buf.push_str("\":");
        self.buf.push_str(&v.to_string());
    }

    pub fn num_f(&mut self, k: &str, v: f64) {
        self.sep();
        self.buf.push('"');
        self.buf.push_str(&esc(k));
        self.buf.push_str("\":");
        self.buf.push_str(&format!("{:.1}", v));
    }

    pub fn bool(&mut self, k: &str, v: bool) {
        self.sep();
        self.buf.push('"');
        self.buf.push_str(&esc(k));
        self.buf.push_str(if v { "\":true" } else { "\":false" });
    }

    pub fn finish(mut self) -> String {
        self.buf.push('}');
        self.buf
    }
}
