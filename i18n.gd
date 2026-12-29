# The text of the game in three languages. The English text is the key, so the code reads as before and
# English needs no table. The fonts come from asset-raw/fonts/make.py.
extends RefCounted

const LOCALES := {"en": "English", "ja": "日本語", "ko": "한국어"}  # each named in its own language
const FONT := preload("res://fonts/Pretendard-Medium.otf")  # English and Korean; no kanji
const JA_FONT := preload("res://fonts/PretendardJP-Medium.otf")
# the large titles and shouts: the font, and how much bolder it is drawn
const TITLE_FONTS := {"ja": [preload("res://fonts/rocknroll_one.ttf"), 0.4],
		"ko": [preload("res://fonts/DaLockWide-Regular.woff2"), 0.0]}
const SLANT := 0.2
const TEXT := {  # [Japanese, Korean]
	# lobby
	"TRADING CARD\nVOLLEYBALL": ["トレカ\nバレーボール", "트레이딩 카드\n배구"],
	"MATCH START": ["試合開始", "경기 시작"],
	"EASY": ["かんたん", "쉬움"],
	"NORMAL": ["ふつう", "보통"],
	"HARD": ["むずかしい", "어려움"],
	"SOUND ON": ["サウンド オン", "소리 켜짐"],
	"SOUND OFF": ["サウンド オフ", "소리 꺼짐"],
	"DECK\nEDIT": ["デッキ\n編集", "덱\n편집"],
	"PLAYER\nPLACEMENT": ["選手\n配置", "선수\n배치"],
	"PLAYER\nMANAGEMENT": ["選手\n管理", "선수\n관리"],
	# team screens
	"BACK": ["戻る", "뒤로"],
	"DECK EDIT": ["デッキ編集", "덱 편집"],
	"PLACEMENT": ["配置", "배치"],
	"PLAYERS": ["選手一覧", "선수 목록"],
	"PLAYER": ["選手", "선수"],
	"ROT": ["ローテ", "로테이션"],
	"LIBERO": ["リベロ", "리베로"],
	"BENCH": ["ベンチ", "벤치"],
	"EMPTY": ["空き", "비어 있음"],
	"Drag to change places. Tap to see the player.": ["ドラッグで入れ替え。タップで選手を表示。",
			"드래그해서 자리를 바꾸고, 눌러서 선수를 확인합니다."],
	"SERVE 1st": ["サーブ1番", "첫 서브"],
	"RIGHT BACK": ["後衛ライト", "후위 오른쪽"],
	"RIGHT FRONT": ["前衛ライト", "전위 오른쪽"],
	"LEFT FRONT": ["前衛レフト", "전위 왼쪽"],
	"LEFT BACK": ["後衛レフト", "후위 왼쪽"],
	"MIDDLE BLOCKER": ["ミドルブロッカー", "미들 블로커"],
	"SETTER": ["セッター", "세터"],
	"OUTSIDE HITTER": ["アウトサイドヒッター", "아웃사이드 히터"],
	"CONTROL": ["技術", "컨트롤"],
	"POWER": ["パワー", "파워"],
	"AGILITY": ["敏捷", "민첩"],
	"BALANCE": ["安定", "균형"],
	"STAMINA": ["体力", "체력"],
	"JUMP": ["跳躍", "점프"],
	"HEIGHT %d cm · %d kg": ["身長 %d cm・%d kg", "키 %d cm · %d kg"],
	"SPIKE %d · BLOCK %d cm": ["スパイク %d・ブロック %d cm", "스파이크 %d · 블로킹 %d cm"],
	"SERVE CARDS": ["サーブカード", "서브 카드"],
	"ATTACK CARDS": ["アタックカード", "공격 카드"],
	"The libero does not serve or attack.": ["リベロはサーブもアタックもしません。", "리베로는 서브와 공격을 하지 않습니다."],
	"MY SET": ["マイトス", "내 세트"],
	"MY BLOCK": ["マイブロック", "내 블로킹"],
	"MY DIG": ["マイレシーブ", "내 디그"],
	"%d/%d (min %d)": ["%d/%d（最少 %d）", "%d/%d (최소 %d)"],
	"SERVE RECEIVE 2/2": ["サーブレシーブ 2/2", "서브 리시브 2/2"],
	"CLOSE": ["閉じる", "닫기"],
	"LOCKED": ["ロック中", "잠김"],
	"A deck needs at least %d %s cards": ["デッキには%d枚以上の%sカードが必要です", "덱에는 %d장 이상의 %s 카드가 필요합니다"],
	"A deck holds at most %d %s cards": ["デッキに入るのは%d枚までです（%sカード）", "덱에는 최대 %d장의 %s 카드를 넣을 수 있습니다"],
	"set": ["トス", "세트"],
	"block": ["ブロック", "블로킹"],
	"dig": ["レシーブ", "디그"],
	# match
	"HOME": ["ホーム", "홈"],
	"AWAY": ["アウェイ", "원정"],
	"SETS  %d - %d": ["セット  %d - %d", "세트  %d - %d"],
	"%s WINS %d - %d\nYOUR PICKS %d / %d (%d%%)\nTAP TO CONTINUE": [
			"%sの勝ち %d - %d\n選んだカード %d / %d (%d%%)\nタップで次へ",
			"%s 승리 %d - %d\n직접 고른 카드 %d / %d (%d%%)\n화면을 누르면 계속"],
	"%s\nPoint %s": ["%s\n%sの得点", "%s\n%s 득점"],
	"A PASS": ["Aパス", "A패스"],
	"ROUGH PASS": ["乱れたパス", "불안정한 패스"],
	"Serve into net": ["サーブがネット", "서브 네트"],
	"Serve out": ["サーブアウト", "서브 아웃"],
	"Serve ace": ["サービスエース", "서브 에이스"],
	"Attack into net": ["アタックがネット", "공격 네트"],
	"Attack out": ["アタックアウト", "공격 아웃"],
	"Attack landed": ["アタック成功", "공격 성공"],
	"Blocked": ["ブロック成功", "블로킹 성공"],
	"Block out": ["ブロックアウト", "블록 아웃"],
	# player names
	"KANG TAEO": ["カン テオ", "강 태오"],
	"SEO YUJIN": ["ソ ユジン", "서 유진"],
	"BAEK DOHA": ["ペク ドハ", "백 도하"],
	"HAN JIWOO": ["ハン ジウ", "한 지우"],
	"YOON SORA": ["ユン ソラ", "윤 소라"],
	"NAM HARU": ["ナム ハル", "남 하루"],
	"MOON RIO": ["ムン リオ", "문 리오"],
	"CHOI BOM": ["チェ ボム", "최 봄"],
}
# names on cards, apart from TEXT: "BACK" on a card is not the BACK button. A line holds six characters;
# a space lets a longer name break.
const CARDS := {
	"SAFE": ["安全", "안전"],
	"FLOAT": ["フロート", "플로터"],
	"POWER": ["強打", "강서브"],
	"SKY": ["天井", "스카이"],
	"JUMP FLOAT": ["ジャンプ フロート", "점프 플로터"],
	"SIDE SPIN": ["横回転", "사이드 스핀"],
	"SHORT": ["ショート", "짧은 서브"],
	"CROSS": ["クロス", "크로스"],
	"STRAIGHT": ["ストレート", "스트레이트"],
	"FEINT": ["フェイント", "페인트"],
	"LONG PUSH": ["プッシュ", "밀어 넣기"],
	"BLOCK OUT": ["ブロック アウト", "블록 아웃"],
	"CUT SHOT": ["カット", "커트 샷"],
	"ROLL SHOT": ["ロール", "롤 샷"],
	"SEAM DRIVE": ["間抜き", "틈새 강타"],
	"QUICK": ["クイック", "속공"],
	"OPEN": ["オープン", "오픈"],
	"BACK": ["バック", "백"],
	"SLIDE": ["移動攻撃", "이동 공격"],
	"PIPE": ["パイプ", "파이프"],
	"KILL LEFT": ["キル 左", "킬 왼쪽"],
	"KILL MIDDLE": ["キル 中央", "킬 가운데"],
	"KILL RIGHT": ["キル 右", "킬 오른쪽"],
	"SOFT LEFT": ["ソフト 左", "소프트 왼쪽"],
	"SOFT MIDDLE": ["ソフト 中央", "소프트 가운데"],
	"SOFT RIGHT": ["ソフト 右", "소프트 오른쪽"],
	"DEEP": ["深め", "깊은 공"],
	"FORWARD": ["前寄り", "앞 대형"],
}
const CARD_CONTEXT := &"card"

static var _added := false


# registers the tables
static func install() -> void:
	if _added:
		return
	_added = true
	var languages := LOCALES.keys()
	for i in range(1, languages.size()):
		var translation := Translation.new()
		translation.locale = languages[i]
		for key: String in TEXT:
			translation.add_message(key, TEXT[key][i - 1])
		for key: String in CARDS:
			translation.add_message(key, CARDS[key][i - 1], CARD_CONTEXT)
		TranslationServer.add_translation(translation)
	var latin: Font = FONT  # a constant cannot be assigned through
	latin.fallbacks = [JA_FONT]  # for the Japanese name in the lobby


static func body_font(locale: String) -> Font:
	return JA_FONT if locale == "ja" else FONT


# sets the game's language, with its font on every control that names none
static func use(locale: String) -> void:
	TranslationServer.set_locale(locale)
	ThemeDB.get_default_theme().default_font = body_font(locale)
	ThemeDB.fallback_font = body_font(locale)


# the font of a large title in "locale", slanted; null keeps the default one
static func title_font(locale: String) -> Font:
	if locale not in TITLE_FONTS:
		return null
	var face := FontVariation.new()
	face.base_font = TITLE_FONTS[locale][0]
	face.variation_embolden = TITLE_FONTS[locale][1]
	face.variation_transform = Transform2D(Vector2(1, SLANT), Vector2(0, 1), Vector2.ZERO)
	return face


# the language to start in: the saved one, else the phone's, else English
static func pick(saved: String, phone: String) -> String:
	if saved in LOCALES:
		return saved
	return phone if phone in LOCALES else "en"
