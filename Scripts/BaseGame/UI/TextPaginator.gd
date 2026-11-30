class_name TextPaginator
extends RefCounted
## Splits a text into pages that fit a Label, for the Dialogue Box and the Tutorial Explainer.


## Greedily fills the label's text area (its custom maximum height) word by word and starts a new page when the next
## word would wrap past its last line. Line breaks in the text stay inside a page. Leaves the label's text changed.
static func split(label: Label, text: String) -> PackedStringArray:
	var words := text.replace("\n", " \n ").split(" ", false)
	if words.is_empty():
		return PackedStringArray([""])
	var line_height := label.get_line_height() + label.get_theme_constant("line_spacing")
	var max_lines := maxi(1, floori(label.custom_maximum_size.y / line_height))
	var pages := PackedStringArray()
	var page := ""
	for word in words:
		var candidate := page + word if page.is_empty() or page.ends_with("\n") or word == "\n" else page + " " + word
		label.text = candidate
		if label.get_line_count() > max_lines and not page.is_empty():
			pages.append(page.strip_edges())
			candidate = word
		page = candidate
	pages.append(page.strip_edges())
	return pages
