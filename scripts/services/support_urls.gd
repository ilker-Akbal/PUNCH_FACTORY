extends RefCounted
## Use the player's chosen game locale. Only the allow-listed paths can be opened.
const BASE := "https://ilker-akbal.github.io/punch-factory/"
const PAGES := {
	"marketing": "",
	"support": "support/",
	"privacy": "privacy/",
	"delete_account": "delete-account/",
	"report_ad": "report-ad/"
}

static func for_game(page: String, game_locale: String) -> String:
	if not PAGES.has(page):
		return ""
	var code := game_locale.strip_edges().to_lower().replace("-", "_").get_slice("_", 0)
	var lang := "tr" if code == "tr" else "en"
	return BASE + lang + "/" + str(PAGES[page])
