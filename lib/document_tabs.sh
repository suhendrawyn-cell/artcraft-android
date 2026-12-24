#!/usr/bin/env bash
# Add a persistent document tab strip to WordCraft only.
# Usage: document_tabs.sh <source-dir> <app> <title>
set -euo pipefail
SRC="${1:?source dir}"
APP="${2:?app}"
TITLE="${3:?title}"
[[ "$APP" == "wordcraft" ]] || exit 0

python3 - "$SRC" "$TITLE" <<'PY'
from pathlib import Path
import sys

src = Path(sys.argv[1])
title = sys.argv[2]
docs = src / "crates/ui-egui/src/documents.rs"
frame = src / "crates/ui-egui/src/app/frame.rs"

d = docs.read_text()
f = frame.read_text()

helper_anchor = "    /// Show open document `id` in the window (View › Window › Switch Windows, quitting).\n"
helper = """    /// Version stamp for the persistent document tab strip.
    pub(crate) fn document_tabs_slot_version(&self) -> Option<u64> {
        use std::hash::{Hash as _, Hasher as _};
        if !self.has_document() || self.ui.backstage {
            return None;
        }
        let mut h = std::collections::hash_map::DefaultHasher::new();
        self.windows.shown().hash(&mut h);
        for doc in self.session.documents() {
            doc.id.hash(&mut h);
            doc.title.hash(&mut h);
            doc.dirty.hash(&mut h);
            doc.active.hash(&mut h);
        }
        Some(h.finish())
    }

    /// Draw the open documents as directly selectable tabs above the ribbon.
    pub(crate) fn show_document_tabs(ui: &mut egui::Ui, app: &mut WordApp) {
        let docs = app.session.documents();
        if docs.len() < 2 {
            return;
        }
        egui::ScrollArea::horizontal()
            .id_salt("wordcraft_document_tabs")
            .auto_shrink([false, true])
            .show(ui, |ui| {
                ui.horizontal(|ui| {
                    for doc in docs {
                        let mut label = display_title(&doc);
                        if doc.dirty {
                            label.push_str(" •");
                        }
                        let response = ui.selectable_label(doc.active, label);
                        if response.clicked() && !doc.active {
                            let _ = app.show_document(doc.id);
                        }
                    }
                });
            });
    }

"""
if "pub(crate) fn show_document_tabs" not in d:
    if d.count(helper_anchor) != 1:
        raise SystemExit("WordCraft documents.rs anchor not found exactly once; no tab patch applied")
    d = d.replace(helper_anchor, helper + helper_anchor, 1)
    docs.write_text(d)
elif "pub(crate) fn document_tabs_slot_version" not in d:
    raise SystemExit("Partial document tab patch found; refusing to continue")

slot_anchor = '            .title_bar(WordApp::title_bar_slot_version, chrome::title_bar::show)\n'
slot = """            .title_bar(WordApp::title_bar_slot_version, chrome::title_bar::show)
            .top(Slot::new("documentTabs").size(SlotSize::Content), WordApp::document_tabs_slot_version, |ui, _cx, app: &mut WordApp| {
                if !stale(app) {
                    documents::show_document_tabs(ui, app);
                }
            })
"""
if '.top(Slot::new("documentTabs")' not in f:
    if f.count(slot_anchor) != 1:
        raise SystemExit("WordCraft frame.rs anchor not found exactly once; no tab slot added")
    f = f.replace(slot_anchor, slot, 1)
    frame.write_text(f)
print(f"  -> added persistent document tabs to {title}")
PY
