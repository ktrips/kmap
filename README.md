# Komap 古地図巡り

現在のGoogle Map上に古地図を重ね合わせ、自分が歩いている場所の「昔の姿」をAIが解説してくれる、
時間旅行気分の散策アプリです。iOSアプリ本体に加えてApple Watch単体でも記録でき、
保存した「My Trips（私の時空旅）」はWebアプリ（`komap.ktrips.net` など）からも
同じGoogleアカウントでログインして見ることができます。

## サマリー

### できること

- **古地図を重ねて歩く**: 江戸〜明治期の東京の古地図を、今のGoogle Mapに重ねて表示する。
  濃さはスライダーで変えられる。設定でリージョン（Japan・Europe・Asia・America）を選ぶと、その地域の古地図が使える
- **その場所の昔を知る**: 今いる場所・撮った写真をもとに、AIがその土地の昔の出来事や物語を語る
- **歩いた記録を残す**: GPSで徒歩ルート・歩数・時間を記録する。iPhoneでもApple Watch単体でも
  記録でき、画面をロックしても続く
- **集めて楽しむ**: 史跡チェックポイントに近づくと御朱印（海外の地図では紋章バッジ）を獲得する。
  写真の投稿・歩いた距離と合わせて「時空ポイント」がたまり、週間ランキングで競える
- **旅を振り返る**: 歩いた記録はAIが書く「旅日記」と、軌跡の上を進む「旅の動画」になる
- **旅を共有する**: 公開した旅はWeb（`komap.ktrips.net`）で誰でも見られ、URLやSNSで共有できる。
  いいね・コメント・友達申請もできる
- **古地図を作る**: 国立国会図書館・Wikimedia Commonsから古地図を探したり、AIで
  ファンタジー地図を作ったりして追加し、「みんなの古地図」として公開できる

### 主な機能

| 分類 | 機能 |
|---|---|
| 地図 | 古地図の重ね表示と濃さの調整、全地図を重ねて表示、現在地を含む古地図の自動選択、大きな現在地マークと進行方向の矢印 |
| 古地図 | リージョン別（Japan・Europe・Asia・America）の同梱古地図、古地図の検索・AIでの作成、追加した古地図の編集と公開、みんなの古地図の取り込み |
| 記録 | GPSでの徒歩ルート記録（バックグラウンド継続）、歩数（CMPedometer＋HealthKit）、Apple Watch単体での記録・iPhoneとの伴走、動きがない時の自動一時停止と8時間での自動終了、GPXファイルの取り込み |
| ゲーム要素 | 御朱印・紋章バッジの自動獲得、時空ポイント（御朱印50pt・写真10pt・1kmごと10pt）、週間ランキング、友達 |
| AI | 場所の物語、旅日記、古地図の範囲・チェックポイントの推定、ファンタジー地図・地図の描き直し（OpenAI／Gemini／Claudeから選択） |
| 写真・動画 | 御朱印・投稿写真の撮影と加工（セピアなど）、旅の動画（MP4）、共有カード画像 |
| 共有・Web | Googleサインインでのクラウド同期、旅の公開と短縮URL、Webでの閲覧（サインイン不要）、いいね・コメント、管理者レポート、TestFlightへの自動招待 |
| 連携機器 | 同じWi-Fi上の連携カメラ・連携プリンター（M5Stackなど）で撮影・プリント |
| Komap Plus | 月額480円／年額3,800円のサブスクリプション。無料版は歩く・御朱印集め・ポイントまで。Plusで写真の追加、場所の詳細（無料は3か所まで）、旅の動画（無料は1本まで）、AIの旅日記、Kindle本の全文（Web、無料は冒頭約10ページ） |

### 技術上のポイント

- **iOSアプリが中心**: 記録・AI生成・写真・動画はすべてiPhoneの中で行う。Webは公開された
  データを表示するだけのビューアで、iOSアプリと直接は通信しない
- **まず端末に保存、クラウドは同期と公開のため**: SwiftDataとApplication Supportに保存するので、
  サインインしなくても電波が悪くても使える。Googleサインインすると、Firestore・Storageに同期する
- **AIのAPIキーはサーバーに置かない**: 各ユーザーが自分のキーを端末のKeychainに保存し、
  `AIClient`が3社のAPIの違いを吸収する。Webは生成済みの文章を表示するだけなので、AIの料金がかからない
- **記録を止めない・なくさない**: バックグラウンドの位置更新、WatchのHKWorkoutSession、
  記録中の軌跡のこまめな下書き保存、GPU不具合で消えた古地図の自動貼り直し
- **権限はセキュリティルールで守る**: 本人のデータは本人だけ、公開データは誰でも読めて持ち主だけが
  書ける。管理者の確認やTestFlight招待では、Firebase Authが検証したトークンのメールアドレスを使う
- **サーバー処理は最小限**: 独自のサーバーは持たず、Cloud Functionsは管理者レポート・
  TestFlight招待・いいね/コメントの件数の更新だけ。Webは`main`へのpushでGitHub ActionsがFirebase Hostingへ自動デプロイする
- **プロジェクトファイルは生成する**: `.xcodeproj`はコミットせず、`project.yml`からXcodeGenで作る。
  APIキーを入れるファイルはGitの管理外
- **古地図の一覧は1か所で管理**: 同梱の古地図・チェックポイントは`catalog/*.json`だけに書き、
  iOS（Swift）・Web（TypeScript）のデータは`scripts/generate-catalog.mjs`で生成する。生成し忘れはCIで検出する
- **軽く・電池にやさしく**: 古地図画像はJPEG（31枚で52.9MB→10.4MB）、Webの公開ページは軽量版の
  Firestore（初回のJS 856KB→555KB）、Watchの位置送信は3秒ごとにまとめる。いいね・コメントの件数は
  Cloud Functionsで公開データに書き込み、一覧で集計しない（改善の記録は`docs/PERFORMANCE.md`）

```mermaid
flowchart LR
  Watch["Apple Watch アプリ"] <-->|WatchConnectivity| App["Komap iOS アプリ<br/>SwiftUI + SwiftData"]
  App <--> Maps["Google Maps SDK"]
  App --> AI["AI<br/>OpenAI / Gemini / Claude"]
  App --> OldMaps["国立国会図書館 / Wikimedia"]
  App <--> Devices["連携カメラ・プリンター"]
  App <-->|同期・公開| Firebase["Firebase<br/>Auth / Firestore / Storage"]
  Web["Web アプリ<br/>komap.ktrips.net"] <--> Firebase
  Web --> Functions["Cloud Functions"] --> ASC["App Store Connect<br/>TestFlight招待"]
  GH["GitHub Actions"] -->|デプロイ| Web
```

以下、機能の詳細、技術構成、セットアップ手順の順に説明します。

---

## 機能の詳細

### 地図・古地図まわり
- 現在地をGoogle Map上に表示。Google純正の現在地マーク（小さく見づらいとの声があったため）
  に代えて、自前描画の大きな現在地マークを写真ピンより必ず前面に表示する
  （記録中はさらに拡大）。歩行記録中はGPSの進行方向（`CLLocation.course`）が
  分かっている間、現在地マークから外向きに小さな三角を突き出して、
  進んでいる方向がひと目で分かるようにする（三角は現在地マークの縁から少し離して表示する。
  静止中など進行方向を算出できていない間は隠す。
  三角の色は選んでいる現在地マークの見た目（`CurrentLocationIconStyle`）に揃える）
- 江戸〜明治期の古地図（同梱サンプル、詳細は後述）を現在の地図に重ねて表示
- **リージョン（Japan・Europe・Asia・America）**: 古地図を地図の中心の位置でJapan（日本）・Europe（ヨーロッパ）・
  Asia（アジア・その他）・America（南北アメリカ）の4つに分け、「設定」→「古地図のデフォルト」の「リージョン」
  （既定はJapan）で選んだリージョンの古地図とチェックポイントだけを、古地図の選択・全地図・現在地からの
  古地図選択・御朱印一覧に出す（`MapRegion`・`OldMapCatalog.isHiddenBySettings`）。リージョンは「古地図を選択」
  画面の一番上の「地域を選択」からも切り替えられる（どちらも`MapSessionState.changeRegion`）。自分で追加した古地図も
  同じ基準で振り分ける。Europeは「北欧旧市街巡り」（アムステルダム〈オランダ〉・ヘルシンキ〈フィンランド〉・
  ストックホルム〈スウェーデン〉・タリン〈エストニア〉）と「西ヨーロッパ」（1900年頃のパリ・モンマルトルの
  芸術家の家めぐり、シェイクスピアの時代のロンドン。各6箇所）、「小説の舞台巡り」（日本と世界の小説の舞台になった
  プラハ〈カフカ・『プラハの春』〉・ウィーン〈『第三の男』〉・ヴェネツィア〈『ヴェニスの商人』〉・ローマ〈『天使と悪魔』〉・
  フィレンツェ〈『冷静と情熱のあいだ』〉・パリ〈ユゴー〉・ロンドン〈シャーロック・ホームズ〉・エディンバラ〈ジキルとハイド、
  ハリー・ポッター〉・ダブリン〈『ユリシーズ』〉・ベルリン〈森鷗外『舞姫』〉。各5〜6箇所）に分かれる。北欧の4都市の旧市街は、実際の海岸線・運河・通り・建物に沿って各国の様式
  （フィンランドのナショナル・ロマンティシズム／スウェーデンのバロック／オランダ黄金時代の銅版画／
  ハンザ都市レヴァル）で描いたオリジナル古地図と、各8箇所のチェックポイントを同梱。これらの地図では
  御朱印（金の印章）の代わりに、紋章学の地・彩色・図形のルールに沿った紋章（クレスト）風バッジを集める
- **みんなの旅・みんなの古地図の並べ方**: iOSの「みんなの旅」「みんなの古地図」とWebの時空旅一覧は、
  リージョンごと（Europe → America → Japan → Asia）に分けて表示し、各リージョンの中は「いいね順」（既定。
  同じ数なら日付の新しい順、さらに距離の長い順）・「日付順」・「距離順」から選んだ順番で並べる
  （iOSは`AppSettings.tripSortOrder`、Webは`web/src/lib/tripRegion.ts`。Webの選択はブラウザに保存）
- **Webの古地図一覧**: Webの公開ページ（サインイン不要）とサインイン後の画面に「古地図」タブを追加。
  全リージョンの古地図をEurope → America → Japan → Asiaの順に並べ、選ぶと今の地図に重ねた表示・
  チェックポイントの一覧・古地図の画像を見られる（`OldMapList`・`OldMapDetail`）
- スライダーで「現在の地図」⇔「古地図」の濃さ（不透明度）を自由に調整
- 「全ての古地図を表示」を選ぶと、同梱・登録済みの古地図とチェックポイントを
  地図上にまとめて重ねて見られる（チェックポイント以外の場所をタップすると、
  その座標を含む古地図があればその単体表示に切り替わる）
- **古地図の選択**（マップ下部・左上どちらからでも開く「古地図を選択」）
  - 一番上に、コンパクトな4つのクイックボタン「現在地」「新地図」「全地図」「地図無し」を横並びで
    表示する。「現在地」は現在地を含む古地図を自動で選び（複数あれば中心が最も近いもの）、
    画面の中心も現在地へ動かす。含む古地図が無い時は、現在地付近の古地図を作る検索画面
    （検索文に現在地の地名・緯度経度が入った状態）へ進む。「新地図」は「設定」→「アドバンス設定」→
    「AI設定」の「新しい地図を追加」がオンの時だけ表示する（AI APIを呼ぶ機能のため既定はオフ）。
    「全地図」は全ての古地図を重ねて表示、「地図無し」は古地図を出さずに歩く
  - 各地図の右側の詳細アイコン（ⓘ）から、古地図の詳細（画像・その上の番号つきチェックポイントの
    ピン・時代・紹介文・範囲・番号に対応したチェックポイントの説明）を見られる。マップ上部中央の
    地図名を押した時の説明シートも、歩行中を含めて同じ形式（`OverlayInfoContent`）で表示する
  - 一覧の最下部に「追加した古地図」（自分が追加したもの）と「みんなの古地図」（クラウドで
    公開されているもの。＋で自分の古地図として取り込める）を並べる
  - 「設定」→「古地図のデフォルト」の「最初に表示する古地図」は「現在地」「全地図」「各古地図」から
    選べる（未設定は「現在地」＝最初に現在地が取れた時に現在地を含む古地図を自動選択）
- **新しい古地図の検索・作成**（古地図選択の「新地図」）。AI（デフォルトのAIプロバイダー）が
  地域の説明から位置範囲・タイトル・時代を推定し、画像は国立国会図書館デジタルコレクション
  （IIIF、APIキー不要）→ Wikimedia Commons（APIキー不要）の順に探す。どちらでも画像が
  見つからない時は、条件に合わせてAIが範囲とチェックポイント5件を考え、古地図風の半透明の
  地図レイヤーで代用する。範囲は「現在の範囲」（既定）・「周囲5km」・「周囲10km」から選べ、
  画面を開いた時の地図の表示範囲（またはその中心から）の内側にだけ地図とチェックポイントを作る。
  「ファンタジー地図を生成」をオンにすると、実在の古地図を探さず、その地域を舞台にした
  架空のファンタジー地図（名前・チェックポイントはAI、絵はOpenAI/Googleの画像生成）を作る
  （Anthropicは画像生成APIが無いため方眼レイヤーで代用）。追加した画像は
  1024×1024pxの正方形に揃えて保存する（Google Maps SDKの描画の制約）
- **追加した古地図の編集**: 詳細画面の「編集」（右上メニュー）から、地図の上でポイントの追加
  （地図をタップ）・削除（ポイントをタップ）、地図名の変更、公開範囲（自分だけ／公開）、
  「地図をアップデート」（説明を入れると、いまの画像をもとにAIが見た目をより綺麗に描き直す。
  OpenAI/Google）、古地図の削除ができる。公開にするとFirestore（`sharedOverlayMaps`）と
  Storageへ画像・範囲・ポイントを上げ、「みんなの古地図」に出る（編集に合わせて自動更新）。
  メインの地図をタップしてポイントを追加する機能は廃止し、追加は編集画面の中だけにした
- **管理者による同梱の古地図のポイント編集**: `kenichiyoshida13@gmail.com`（`AuthService.adminEmail`）で
  サインインしている管理者だけ、同梱の古地図にポイントを追加・削除できる（一般のユーザーには出ない）。
  - iOS: 地図を3秒長押しして、名前・説明を入力して追加。ポイント詳細シートや一覧のゴミ箱から削除（非表示）
  - Web: 古地図の詳細で地図をタップして追加。ピンまたは一覧の「削除」で非表示（`window.confirm`で確認）
  - 追加・非表示は元のデータを書き換えず、Firestoreの`adminCheckpoints`に保存する（`AdminCheckpointCloud`）。
    全員のアプリ・Webに反映され、読みは誰でも、書きは管理者だけ（`firebase/firestore.rules`）。
    端末は最後に読んだ内容を保存しているので、オフラインでも表示できる
  - 名前・画像の変更と「変更を元に戻す」は従来どおり端末内の「上書き」（`OverlayOverrideStore`）で、
    その端末だけで有効
- **アイコンのバッジ**: アプリアイコン右上の赤い数字は、「未完了の記録」（記録中の旅、または「完了」後に保存・破棄をまだ決めていない記録）と「未開封の新しい古地図」（アップデートで増えた同梱の古地図のうち、まだ開いていないもの）の合計。
  古地図は一度選ぶか詳細を開くと数えなくなる。選んでいるリージョンの外の古地図は数えない。バナー通知は出さず、バッジの許可だけを数字が出る時に求める（`AppBadgeService`）。
  未完了の記録は途中の状態を保存せず、アプリを開いている間の状態だけで判定する。
  「マイ時空旅」の「時空ポイント」の上に「お知らせ」カード（`BadgeNoticeCard`）を出し、バッジの数字が何を数えているかを並べる。
  新しい古地図の行をタップするとその古地図を地図に表示して数字が減り（「すべて確認済みにする」でまとめて消すこともできる）、
  未完了の記録の行はマップタブへ移る（保存・破棄を選ぶと減る）。数えるものが無い間はカードを出さない
- 史跡チェックポイントをタップした時に出る名前表示は、GPSの更新やカメラのパン・ズームで
  巻き添えに閉じられることなく、タップした状態のまま表示され続ける
- 歩行中にGoogle Maps SDK側のGPU不具合で古地図が透明になって消えてしまっても、
  古地図メニューからもう一度（同じ古地図であっても）選び直すだけで、オーバーレイを
  貼り直して復帰できる。加えて、徒歩ルート記録中（iPhone本体・Apple Watch伴走どちらでも）は、
  GPSの更新が来ない（信号待ち・写真撮影等で静止している）間やカメラを操作していない間も、
  一定間隔（4秒ごと）でオーバーレイを自動的に貼り直し続けるため、手動で選び直さなくても
  古地図が消えたまま長時間戻らない状態になりにくい
- 歩行中も、マップ上部中央の地図名を押すと地図の説明シートが開く（GPU不具合で古地図が
  消えた時のための「古地図を再読み込み」ボタンは、歩行中だけそのシートの中に出る）
- マップ左上・下部どちらの「古地図選択」からも、歩行記録中かどうかによらず選び直しシートが
  開き、実際に別の古地図へ切り替えられる（以前は歩行中だけシートを開かず貼り直しのみ行って
  いたため、歩きながら古地図を変更できなかった）

- **表示のパフォーマンス**: 地図の描画フレームレートを60Hzに抑え（既定は最大）、古地図の上では
  不要な立体の建物・屋内地図の描画を止めている。古地図・チェックポイントの参照はID索引と
  キャッシュで行い、写真は一覧・地図ピン用にImageIOで必要なサイズだけ縮小読み込み
  （`StampPhotoStore.thumbnail`）する。写真の縮小は実ピクセル数（`format.scale = 1`）で行い、
  以前の版で巨大なまま保存された写真は、起動後に一度だけ長辺1600pxへ縮小し直す

### 記録・ゲーミフィケーション
- 「スタート」でGPSによる徒歩ルートの記録を開始。「完了」を押すと、大きな「保存」ボタンと
  小さな「破棄」ボタン（誤操作防止の確認つき）で記録を残すか選べる
- 記録中は画面をロックしたりアプリをバックグラウンドに回しても、位置情報のバックグラウンド
  更新（`UIBackgroundModes: location`）でGPS記録を継続する。実際に継続させるには「常に許可」
  への昇格が必要なため、記録を始めた瞬間にまだ「使用中のみ許可」であればアップグレードを促す
  （起動直後にいきなり「常に許可」を求めず、必要になったタイミングで聞くApple推奨の方式）。
  記録中以外はバックグラウンド更新をオフに戻し、余計なバッテリー消費を防ぐ
- 「スタート」を押すと現在地へズームし、古地図が未選択の場合は自動で表示、
  不透明度も50%まで引き上げる。「全ての古地図を表示」がオフになるなど記録中に
  古地図の選択が意図せず外れても、自動で立て直して表示が消えないようにする
- 記録中は過去に保存済みの軌跡・投稿写真ピンを薄く表示し、今歩いている軌跡だけ
  ひときわ濃く太い色で描いて歩き進めている実感を強める
  （軌跡はChaikinのコーナーカット法で滑らかに描画）。軌跡描画は新しく増えた区間だけを
  差分で追記する方式のため、長時間歩いてもGPS更新1回あたりの処理が重くならない。
  古地図自体は、記録中かどうかによらず常にスライダーの不透明度のまま全体を表示する
  （以前あった「通った場所だけくっきり見せる」演出は、重い画像合成が歩行中の表示の
  もたつき・消失の原因になっていたため廃止した）
- 歩数はCMPedometerに加えてApple Health（HealthKit、読み取りのみ）からも取得し、
  取得できればWatch・iPhoneのセンサー値を統合したより正確な歩数を優先して保存する
- Apple Watch単体でも同じ記録ができ（iPhoneを開いていなくても可）、iPhone側にも
  リアルタイムで軌跡・御朱印・写真投稿が同期される。Watch単体で記録を始めた後に
  iPhone側アプリを開いた場合も、直近の状態を読み直してすぐに連動状態に追いつく
- iPhoneで「スタート」した記録でも、Apple Watchが接続していれば裏でWatch自身のGPSも
  「伴走」させ、iPhone単体より多くの点を捉えられていればそちらの軌跡を表示・保存する
  （画面上はいつも通り「iPhoneでの記録」のまま。Watchの画面も「iPhoneと連動中」の
  表示を変えない）
- 古地図ごとに置かれた史跡チェックポイントに近づくと「御朱印」を自動で獲得
  （Europeの古地図では、チェックイン画面・御朱印帳のグリッドに紋章風バッジを表示。
  未獲得は灰色の盾。意匠は`HistoricSite`の`crestSymbolName`/`crestTintHex`、描画は
  `CrestBadgeCatalog`（`Komap/Views/Stamps/CrestBadge.swift`））
- 御朱印を1件獲得するごとに50pt、ウォーキング中に自由なタイミングで写真を投稿すると1枚10pt
  （史跡の御朱印時の写真とは別枠）、歩いた距離に応じても1kmあたり10pt（端数の距離分も比例して
  加算）を獲得できる。「My Trips」の「時空ポイント」カードから開ける履歴は、旅（`WalkRoute`）
  ごとに新しい順でグルーピングし、それぞれ御朱印ポイント・写真投稿ポイント・歩いたポイントの
  内訳とその旅の合計を表示する（どの旅にも紐付かない古いデータは「その他」にまとめる）
- 「My Trips（私の時空旅）」タブで、歩いた記録を古地図ごとにグルーピングして一覧表示
  （直近3件のみ表示し、「それ以前を表示」で全件展開）。日時は`YYYY/M/D HH:MI`形式で表示。
  御朱印・アップした写真（チェックポイント／プラスポイントに分けて4枚横並び）・
  保存した物語・感想（メモ）もまとめて見返せる
- 「マイ時空旅」の「時空ポイント」カードの下にある「後から旅を追加」から、GPS記録の
  「スタート」を使わずに、スマートウォッチや他アプリで記録済みのGPXファイル（`.gpx`）を
  取り込んで時空旅を追加できる。使った古地図を選んでGPXファイルを選ぶだけで、
  `<trkpt>`/`<rtept>`の軌跡（`<time>`があれば開始・終了日時もそのまま）を読み取って
  `WalkRoute`として保存する（`Komap/Services/GPXParser.swift`）
- 「My Trips」タブ上部のセグメントピッカーで「マイ時空旅」「マイ御朱印」「みんなの旅」の
  3つを切り替えられる。「マイ時空旅」は一番上に「時空ポイント」カードを配置。「マイ御朱印」は
  同梱・登録済みの古地図ごとに獲得済み御朱印をまとめて見られる一覧（旧・マップ左上の
  専用アイコンから開いていたものをここに統合）。「みんなの旅」はWeb版と同じ`sharedTrips`
  （自分の公開分も含む）を開始日時が新しい順に、左にサムネイル写真を添えた行で一覧表示し、
  タップすると旅日記・御朱印/投稿写真の説明・写真（タップで拡大）を見られる閲覧専用の
  詳細シートが開く
- 「みんなの旅」の一番上には、今週のポイントが多い順の全ユーザーランキング
  （1位には王冠アイコン、ユーザー名・今週のポイント・通算ポイントを表示）を掲出。
  右上の「友達を招待」から、メールアドレス（相手が未サインインでも送れ、後でサインインした時に
  届く）またはユーザー名（表示名の前方一致検索）で友達申請を送れ、届いた申請はその場で
  承認・却下できる（相互承認で成立する`friendships`。ランキング自体は友達に限らず全ユーザーが
  対象）
- マップ画面左上に「マイ時空旅」「古地図選択」、右上に「セットアップ」のボタンを配置し、
  メニューを開かずワンタップでそれぞれの画面・シートへ移動できる（御朱印は「マイ時空旅」の
  「マイ御朱印」タブから見るため、マップ画面には専用アイコンを置いていない）
  （「このアプリについて」セクションに、GitHub READMEへの「Komapの使い方」リンクと、
  Amazonへの「Komapの作り方 Kindle本」リンクを設置）
- マップ上部中央に選択中の古地図名を表示。タップするとその地域の時代・簡単な説明と、
  チェックポイントの名前・簡単な説明の一覧をモーダルで見られる
- 「設定」の「写真の加工」で、御朱印・投稿写真の撮影・追加時に自動で適用する加工
  （なし／鮮やか／セピア／ビンテージ風）を選べる
- 「設定」の「記録の自動制御」（既定でオン）で、iPhone・Apple Watchのどちらで記録していても
  気づかず長時間GPSが回りっぱなしになるのを防ぐ。選んだ時間（1・5・10・20分、既定5分）
  以上動きがない状態が続くと記録を自動的に一時停止し（動き出すと自動で再開）、
  動いているかどうかによらず8時間を超えたら自動的に保存して記録を終了する
- Apple Watch単体・iPhoneでの伴走のどちらでも、動きがない自動一時停止・最長8時間の
  自動終了はWatch側の`WatchWorkoutLocationTracker`にも同じ仕組みで実装しており、
  iPhoneの「設定」の切り替え（オン/オフ・一時停止までの時間）はWatch接続時に自動で同期される
- **Apple Watchの電池を守る仕組み**: 使っていない時にWatchアプリが電池を消費しないよう、
  - 一時停止中はGPSを止める（手動の一時停止）か、精度と更新頻度を落とす（動きがない時の自動一時停止。
    動き出したかどうかだけを見る）
  - 最長8時間・動きがない時の自動一時停止の判定は、GPSの更新が来ない静止中も30秒ごとのタイマーで行う
  - 一時停止のまま1時間たったら、止め忘れとみなしてそれまでの軌跡を保存して終える
  - iPhoneは記録中、30秒ごとにWatchへ状態を送り直す（`stateUpdatedAt`）。90秒以上途絶えたら、
    iPhoneのアプリが落ちた・強制終了されたとみなしてWatchの伴走のGPSを止める。古い「記録中」の
    状態が残っていても、Watchを開いただけで伴走が始まることはない。iPhoneのアプリが終了させられた
    時は、その場で「記録していない」状態をWatchへ送り、すぐに伴走を止める
  - ワークアウトがコントロールセンターなどから終了された時や、Watchアプリが記録中に落ちて
    watchOSがワークアウトを残したまま起動し直した時（`handleActiveWorkoutRecovery`）も、
    ワークアウトとGPSを確実に止める
  - iPhoneへの位置の送信は、1点ごとではなく3秒ごとにまとめて送る（`watchLocationUpdate`の`lats`/`lons`）。
    自動一時停止から歩き出した時は、Watchの画面も「記録中」に戻す
- 「設定」→「アドバンス設定」の一番上「AI設定」で、デフォルトのAIプロバイダー
  （OpenAI／Google／Anthropic、既定はOpenAI）と、それぞれのAPIキー、「新しい地図を追加」の
  オン・オフ、Google Mapsの設定状況を確認できる（キーはこの端末のKeychainに保存）。
  物語・旅日記・古地図検索などの生成処理は、ここで選んだプロバイダーのAPIを
  `AIClient`経由で呼び出す（OpenAI: gpt-4o-mini／Google: gemini-2.5-flash／
  Anthropic: claude-haiku-4-5。画像生成はOpenAI: gpt-image-1／Google: gemini-2.5-flash-image）。
  選択中のプロバイダーのキーが未設定なら、そのプロバイダー名で入力を案内する。
  GoogleのAPIキーで「blocked」エラーが出る場合は、キーの「APIの制限」に
  Generative Language APIが許可されていないため、Google AI Studioで作ったGemini用の
  キーを使うか、Cloud ConsoleでそのキーにこのAPIを許可する
- 「設定」→「アドバンス設定」→「連携機能」から、同じWi-Fi上の外部機器と連携できる
  - **連携カメラ**: ホスト名/IPを設定すると、御朱印チェックイン・写真投稿の画面に
    「連携カメラで撮る」が追加される（画像バイナリを直接返すタイプ、JSONで画像URLを
    返すタイプのどちらにも対応）
  - **連携プリンター**: 撮影・追加のたびに自動転送するトグルに加え、御朱印・投稿写真の
    詳細画面の「連携プリント」ボタンからその場で転送できる。転送方式（直接送信の
    multipart/form-data、または画像をアップロードしてURLを渡すGET）・大きさ（極小/小/中/大）・
    画質・ファイル形式（JPEG/PNG）・白黒変換を設定できる。設定画面の「テストプリント」から、
    入力したURL（既定`https://komap.ktrips.net/`）のQRコードを実際に連携プリンターへ
    送信して動作確認でき、失敗した場合はエラー内容（HTTPステータスや接続エラーの理由）を
    その場に表示する。転送先がHTTPステータス413（Payload Too Large）を返した場合は、
    M5Stackなど簡易なHTTPサーバーのバッファ上限を超えていることが多いため、
    「写真の大きさ」を下げる・「転送方式」を「写真のURLを渡す」に切り替えるよう
    具体的に案内するメッセージを表示する
- 投稿した写真を開くと、同じ時空旅の他の写真へ左右のフリックで移動できる。
  チェックイン（御朱印）の詳細と投稿写真の詳細は、写真の下を同じ2段の表示にそろえている
  （`PhotoDetailActionRow`）: 1段目に日付（左）と「公開／非公開」「削除」（右）、2段目に
  「写真を変更」「連携カメラ」「連携プリント」を横一線。「写真を変更」を押すとまずカメラが開き、
  左下のボタンからライブラリの写真にも切り替えられる。「非公開」は時空旅自体は公開中でも、
  その写真だけ「みんなの時空旅」から外す。「削除」はクラウド上のコピーも含めて削除する
- **旅の動画**: 時間旅の詳細画面の旅日記ボタンの下の「動画を再生」で、歩いた軌跡の上を
  アイコンが進み、写真（投稿写真・写真つきの御朱印）の地点で写真を大きく（動いている
  ポイントから遠い側にずらして）表示する動画（MP4、720px幅の縦長）を作って再生する。背景は
  画面に表示中の地図（古地図・チェックポイント入り）のスナップショット。動画は端末に保存して
  再利用し（長押しで作り直し）、作成後は再生ボタンの右に共有ボタンを出す（共有シートの
  「ビデオを保存」で写真ライブラリへ保存できる）。サインイン中はクラウド（Storage）にも上げ、
  共有リンクを旅日記の末尾（Webの旅日記にも同じリンクが載る）にセットする。旅日記では、いいねの横の
  「動画」ボタン（端末に動画があればアプリ内で再生、無ければ共有リンクを開く）から再生できる。
  動画を作った旅では、時間旅の詳細画面・旅日記の地図を押しても動画を再生できる（地図の右下に
  「動画を再生」を表示。端末に動画が無い時はクラウドの共有リンクを開く）
- 時間旅の詳細画面は、名前（使った古地図）＋公開状況（例：「公開中」「自分だけ」「マップ非表示」）
  ／日付・距離・歩数・時間（`YYYY/M/D HH:MI`形式）／御朱印・写真・いいねの件数／感想と
  「旅日記を作成する」ボタン／御朱印・チェックポイント／投稿した写真／コメント、の順に
  整理して表示する。公開状況の表示をタップすると、そのままメニューで公開範囲
  （公開／自分だけ／非表示）を切り替えられる
- 「旅日記を作成する」から、その旅の名前・使った古地図・巡った御朱印スポットの詳細・
  投稿写真・感想をもとに、AIが「旅日記」を生成する（OpenAI APIキーが必要）。御朱印スポットの
  詳細は、既にAIで生成済みなら（チェックポイント詳細シートと同じキャッシュを）そのまま
  再利用し、無ければこの時に生成してキャッシュに保存するため、アプリの他画面と旅日記とで
  内容が一致する。生成済みなら「旅日記を読む」ボタンとその場で作り直せる再生成ボタンに
  切り替わる。旅日記画面は、時間旅の詳細画面とほぼ同じヘッダー情報（名前・公開状況・日時・
  距離・歩数・件数。ただし名前の横の古地図名は表示しない）・AIが書いた200字程度のサマリー
  （見出しは「（使った古地図名）の時空旅」）・歩いたルートの地図・御朱印・チェックポイント
  （写真＋説明）・投稿した写真（写真＋説明）をこの順に並べた、見返して楽しいスクラップブック
  形式で表示する。旅日記があるかどうかは「My Trips（私の時空旅）」一覧にも📖アイコンで
  表示される（Web版の一覧も同様）。投稿写真の見出しは、付けた名前があればそれを、
  無ければGPSから取得した場所名を使う（名前を付けていて場所名も別にある場合は場所名を
  小さく添える）。写真をタップすると前後にスワイプできる詳細シートが開いて大きく見られる
- 時間旅の詳細画面のヘッダーは「マイ時空旅：（使った古地図名）」。公開中の時空旅では、
  いいねの横と右上「...」メニューの両方から、その旅の要約カード画像を生成し、
  Web版の個別URL（`komap.ktrips.net?t=<短縮ID>`）を添えたメッセージ
  「Komapで古地図巡りしよう！旅日記はこちら（URL）」と一緒に、標準の共有シート
  （LINE・SNSなど）で送れる。要約カード画像の地図部分は、画面に表示中の地図
  （現在地図＋古地図オーバーレイ＋歩いたルート＋御朱印マーカー）をそのままスナップショット
  したもの（取得できない場合のみ簡易描画にフォールバック）。御朱印・チェックポイントと
  投稿した写真は件数の上限なく全件を並べて表示する。共有URLの短縮IDは、時空旅のUUID
  （16バイト）をBase64URLエンコードした22文字で、サーバー側の対応表を持たない可逆変換
  （`Komap/Models/UUID+ShortID.swift`／Web側は同じロジックの`web/src/lib/tripShortId.ts`）。
  以前発行した`?trip=<UUID>`形式のリンクも引き続き開ける

### クラウド連携
- 追加した古地図をFirestore（`sharedOverlayMaps/{id}`）とStorage（`sharedOverlayMaps/{uid}/{id}.jpg`）で
  公開でき、他のユーザーが「みんなの古地図」から自分の端末に取り込める（読み取りは誰でも可、
  書き込み・削除は持ち主のみ。ルールは`firebase/*.rules`に追加済みで、
  `firebase deploy --only firestore:rules,storage`で反映する）
- Googleでサインインすると、保存した地点・御朱印・時間旅（歩いたルート）・投稿写真がクラウド
  （Firestore）に同期され、Webアプリからも同じ記録を閲覧できる
- **データの置き場所**: 旅・御朱印・投稿写真・物語の正本はクラウドの`users/{uid}/…`（写真は本人のStorageの1か所）。
  iOSアプリの端末のデータは控えで、保存したらクラウドに上げ、起動・サインイン・「マイ時空旅」を開いた時に
  クラウドと合わせる（`CloudSync`: クラウドにしか無いものは取り込み、名前・感想は新しい方、公開の印などはクラウドに
  合わせる。前回クラウドにあったのに消えたものは端末からも消し、まだ上がっていないものは上げる）。
  同じGoogleアカウントなら、iOS・Web・他のスマホで同じ旅が見える
- **公開（みんなの時空旅）**: 旅の文書の`isSharedPublicly`だけで切り替える。ルールで「本人、または公開中なら誰でも
  （サインインなしでも）読める」にしており、公開用のコピーは作らない。御朱印・投稿写真が見られるかは旅の公開状況に従う。
  公開ページに必要な投稿者名・写真の一覧・いいね/コメントの件数は、Cloud Functions（`functions/src/sharedTrips.ts`）が
  旅の文書に書き込む。一覧は全ユーザーの`walkRoutes`から公開中のものを探す（コレクショングループクエリ、
  インデックスは`firebase/firestore.indexes.json`）。いいね・コメントは`sharedTrips/{tripId}/likes|comments`。
  Cloud Functions が書く項目（件数・写真の一覧・投稿者名・`tripId`）は、ルールで本人も書き換えられない。
  以前のiOSアプリが作っていた公開用のコピーは、Webの管理者レポートの「コピーを削除」（`cleanupLegacySharedTrips`）で片付ける
- iOSアプリの「マイ時空旅」「マイ御朱印」・保存した物語・ポイント・地図の軌跡と獲得済みの御朱印には、サインイン中のアカウントで
  保存した記録だけを出す（旅・御朱印・投稿写真・物語の`ownerUserID`、`AccountOwned`）。サインインしていない間は、
  サインインせずに保存した記録だけが見える。この項目を持つ前の記録は、サインインした時に一度だけ、
  クラウド（`users/{uid}/walkRoutes`・`stamps`・`photoPosts`・`places`）に同じIDがあるものをそのアカウントのものにする
  （`CloudSync`）。サインインより前に記録していたものは、「設定」の「すべてクラウドに同期」で今のアカウントのものになる
- 御朱印・投稿写真の画像本体はFirebase Storageへ自動アップロードされ、Web側やシェア時にも
  画像そのものを見られる
- Webアプリの「時空旅」タブは、サインイン後も自分の記録（My Trips）と他ユーザーが
  公開した時空旅の両方を一覧表示する（自分の記録が重複しないよう、公開中の
  自分の記録は「自分の記録」側にのみ表示）。公開されている記録（自分の公開中の
  記録・他ユーザーの記録のどちらも）には🌐アイコンを表示し、サインイン中であれば
  自分の記録に限り一覧・詳細から時空旅の名称・感想を直接編集できる。Webで変えた名称・感想は、
  iOSアプリの「My Trips」を開いた時（と「設定」のクラウド同期時）に端末へ取り込まれる。
  どちらで変えたものが新しいかは`walkRoutes`の`detailsUpdatedAt`で比べ、新しい方を残す
  （端末の古い名称・感想でクラウド側を上書きしない）
- 時空旅の詳細では、歩いたルートの地図に実際に使った古地図をオーバーレイ表示。
  統合済みの古地図ID（後述）を使う過去の記録・地点でも、統合先の古地図（タイトル・画像）を
  正しく表示する（iOSアプリ側も同様に統合先を解決して表示）
- 時空旅（`sharedTrips`）にいいね・コメント機能を搭載。WebアプリとiOSアプリ（マイ時空旅の
  一覧・詳細）のどちらから付けても同じFirestoreサブコレクション（`likes`/`comments`）に
  記録され、双方向に反映される
- Web公開ページ（`komap.ktrips.net`）の時空旅詳細は、iOSアプリで旅日記を開いた時と同じ
  順序（ヘッダー情報／サマリー／地図／御朱印・チェックポイント／投稿した写真）で表示する。
  サマリーの見出しは「（使った古地図名）の時空旅」。AI呼び出しはiOSアプリ側のみで行い、
  Web側は生成済みのMarkdown本文と、公開時に一緒に同期される御朱印・投稿写真それぞれの
  説明文（アプリの旅日記と同じ内容）をそのまま表示するだけ。旅日記が未生成の時空旅では、
  サマリー部分だけ省いてヘッダー情報・地図・御朱印・写真を表示する。ヘッダーの
  御朱印・写真・いいねの件数行では、いいねはコンパクトなアイコンボタン（❤️/🤍＋件数）と
  して埋め込み、投稿者名は「投稿者：」ラベルを付けず日付の右横に表示する。日付・投稿者名の
  行には、歩いた距離・歩数・時間も同じ1行に並べて表示する
- 個別の時空旅は`komap.ktrips.net?t=<短縮ID>`（旧`?trip=<UUID>`形式も引き続き有効）の
  ようなURLで直接リンクできる。選択している時空旅IDはURLのクエリパラメータと常に同期し、
  ブラウザの戻る/進むにも追従する（`web/src/lib/useSelectedTripId.ts`）
- 未サインインの訪問者でも、Web公開ページ（`komap.ktrips.net`）で「そうだ、時空旅しよう」
  としてサインインなしに公開済みの時空旅（sharedTrips）を地図・写真つきで閲覧できる。
  現在そのページを見ている人数（閲覧人数）もリアルタイムに表示される
- Web版のサインイン後の一覧は「時空旅」「古地図」の2つのタブ。iOSアプリで保存した物語は「古地図」タブの
  一番下に並ぶ。右上のアカウントのアイコンを押すと、ログアウトと（管理者のみ）「管理者レポート」のメニューが出る。
  管理者レポートでは、既存のFirestoreデータから「サインインのみ／時空旅を開始／御朱印を収集／時空旅を共有済み」
  というユーザーの利用フェーズを集計して確認できる
- Web公開ページ右上には、時空旅の一覧を見ている間は「使い方」ボタン（Web版でできることを
  簡潔にまとめつつ、iOSアプリでできることを強く訴求するモーダルを表示。末尾の
  「Googleでサインインして、iOSアプリを始める」ボタンからそのままサインイン
  （→TestFlight招待メールの自動送信）に進める）、個別の時空旅を開いている間は
  代わりに「ログイン」ボタン（Googleサインインボタンと同じ配色）を表示する。モバイルでない
  （720px超の）画面幅では、時空旅を開いても左の一覧メニューは収納されずそのまま表示され続ける
  （`web/src/lib/useIsMobile.ts`、サインイン後・未サインインの公開閲覧画面どちらも対応）。
  「そうだ、時空旅しよう」「Googleでサインイン」の案内はモバイルでない時はヘッダー下ではなく
  右側の表示ペインの空状態（何も選んでいない時）に表示し、ヘッダーの「ログイン」ボタンは
  モバイルでない時は「旅を選んでいるかどうか」を基準に表示する
- iOSアプリで旅の動画を作ってクラウドに上げた時空旅は、Web版の時空旅詳細にも「旅の動画」を
  小さく表示し、その場で再生できる。「別ウィンドウで開く」で画面いっぱいに大きく再生する（`tripVideoURL`）
- 公開中の時空旅のWeb表示（`sharedTrips`）は公開した時点のコピーのため、後から作った動画・説明・写真は、
  iOSアプリの「設定」のクラウド同期（公開中の時空旅をまとめて作り直す）か、その旅の詳細での編集・
  動画の作成で反映される
- 旅日記（iOS・Webとも）で御朱印・チェックポイントや投稿写真を押すと、写真を大きく・説明を全文で
  表示し、左右のスワイプ（Webは矢印ボタン・矢印キーも）で前後のポイントへ移れる
  （iOS: `JournalPointPagerSheet`、Web: `PhotoLightbox`）
- サイドバー下部に「Komapの作り方 Kindle（一部無料）」ボタンがあり、Kindle原稿
  （原稿の全文はリポジトリに置いていない）の冒頭部分だけを切り出したプレビュー
  （`web/public/kindle-preview.md`）をその場で読める。プレビュー内・サイドバー最下部
  （「この続きはKindle本で」）の両方にAmazonの購入リンクを設置している
- 時空旅一覧はコンパクトな2行表示（1行目：旅名＋古地図名＋公開マーク、
  2行目：日付・距離・歩数・投稿者名・いいね数・コメント数）
- 「使い方」モーダルの末尾、およびiOSアプリの「設定」→「このアプリについて」に、
  現在のアプリバージョン（例：`1.0 (22)`）を表示する。iOS側はBundleから動的に
  読むため常に実態と一致するが、Web側は手動で更新する定数（`web/src/version.ts`）
- iPhoneでWeb公開ページを「ホーム画面に追加」すると、iOSアプリ本体と見分けられる
  よう「WEB」の帯を付けた専用アイコン（`apple-touch-icon.png`）が使われる
- Webの公開ページ（未サインイン）は、リアルタイム更新の無い軽量版のFirestore（`firebase/firestore/lite`）
  だけで表示し、最初に読み込むJSを約33%減らしている。リアルタイム購読が要る完全版は、サインイン後に
  読み込む（`web/src/lib/firebase.ts`）。購読の処理は`useRealtimeCollection`に共通化
- 時空旅のいいね・コメントの件数は、Cloud Functionsが`sharedTrips`の公開データに書き込むため、
  一覧を開くたびに件数を集計しない（設定は「2-4-1」を参照）

## 技術構成

| 項目 | 内容 |
|---|---|
| iOS UI | SwiftUI（iOS 17+） |
| iOS 地図 | Google Maps SDK for iOS（Swift Package Manager） |
| 位置情報 | CoreLocation |
| 歩数 | CMPedometer + HealthKit（歩数の読み取りのみ） |
| Watch連携 | Apple Watch単体アプリ（WatchOS）+ WatchConnectivity |
| ローカル保存 | SwiftData（保存した地点・物語・時間旅・御朱印・投稿写真） |
| AI | デフォルトのプロバイダー（OpenAI／Google Gemini／Anthropic Claude）のAPIを`AIClient`経由で呼び出し。画像生成はOpenAI・Google |
| 古地図画像の検索 | 国立国会図書館サーチ（OpenSearch）+ デジタルコレクションIIIF、Wikimedia Commons（いずれもAPIキー不要） |
| 動画生成 | AVFoundation（`AVAssetWriter`）で軌跡・写真をフレーム描画してMP4化 |
| クラウド同期 | Firebase Authentication（Googleサインイン） + Cloud Firestore + Firebase Storage（画像） |
| Webアプリ | Vite + React + TypeScript、Firebase JS SDK、Google Maps JavaScript API |
| iOSプロジェクト管理 | [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`project.yml` から `.xcodeproj` を生成） |
| CI/CD | GitHub Actions（`main`へのpushでWebアプリをFirebase Hostingへ自動デプロイ） |

`.xcodeproj` はリポジトリにコミットせず、`project.yml` から都度生成する運用です（`.gitignore` 済み）。

## リポジトリ構成

```
project.yml                 # iOS: XcodeGenのプロジェクト定義（iOS + Watchの両ターゲット）
Config/Secrets.xcconfig     # iOS: APIキー（Google Maps）などのビルド設定
Komap/                      # iOSアプリ本体（詳細は後述）
Komap Watch App/             # Apple Watch単体アプリ（スタート/一時停止/終了・保存確認など）
firebase.json               # Firebase Hosting / Firestore の設定
.firebaserc                 # Firebaseプロジェクトのエイリアス（要編集）
firebase/
  firestore.rules            # Firestoreセキュリティルール（本人のplaces/stamps/walkRoutes/photoPostsのみ読み書き可、sharedTrips・sharedOverlayMapsは閲覧のみ全員可）
  firestore.indexes.json
  storage.rules               # Firebase Storageセキュリティルール（御朱印・投稿写真の画像本体。sharedPhotos・sharedOverlayMapsは未サインインの訪問者も含め閲覧のみ全員可）
scripts/
  clean-derived-data.sh       # KomapのXcode DerivedData（ビルド成果物・インデックス）を削除（launchdで毎日実行する想定）
web/                         # Webアプリ本体（Vite + React）
.github/workflows/
  deploy-web.yml              # main へのpushでWebアプリをFirebase Hostingへ自動デプロイ
  catalog-sync.yml            # catalog/*.json と生成ファイルの食い違い（生成し忘れ）を検出
docs/
  CHANGELOG.md                # 主な機能追加・変更の更新履歴
  PERFORMANCE.md              # パフォーマンス改善・見つけた不具合・今後の候補のリスト
  Kindle_KDP出版マーケティング情報.md # Kindle本の出版用マーケティング情報
  cover_assets/               # Kindle本の表紙画像
private/                      # （.gitignore済み）Kindle本の原稿（全文）。公開リポジトリには置かない
catalog/
  old_maps.json               # 同梱の古地図の一覧（iOS・Web共通の元データ。追加・変更はここだけ）
  historic_sites.json         # 同梱の史跡チェックポイントの一覧（同上）
scripts/
  generate-catalog.mjs        # catalog/*.json から iOS（Komap/Models/Generated/）と Web（web/src/lib/generated/）のデータを生成
  global_maps/                # 海外の古地図の描画スクリプト（OpenStreetMapのデータから各地域の様式で描く）
```

---

## Part 1: iOSアプリのセットアップ

### 1-1. 前提ツール

- Xcode（最新版を推奨。iOS 17以降のシミュレータ/実機が必要）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）

### 1-2. Google Maps APIキーの取得と設定

1. [Google Cloud Console](https://console.cloud.google.com/) でプロジェクトを作成し、
   「Maps SDK for iOS」を有効化してAPIキーを発行します。
   （手順: https://developers.google.com/maps/documentation/ios-sdk/get-api-key）
2. `Config/Secrets.xcconfig` を開き、`GOOGLE_MAPS_API_KEY` に発行したキーを設定します。

```
GOOGLE_MAPS_API_KEY = ここに実際のAPIキーを貼り付け
```

> このキーが未設定（デフォルト値のまま）の場合、アプリ起動時にセットアップ案内画面が表示され、
> 地図タブは利用できません。

### 1-3. AI APIキーの設定

- 使いたいAIプロバイダーのAPIキーを発行してください:
  [OpenAI Platform](https://platform.openai.com/)（既定）、
  [Google AI Studio](https://aistudio.google.com)（Gemini）、Anthropic Console（Claude）。
- キーはビルド時に設定する必要はありません。アプリを起動し、「設定」→「アドバンス設定」→
  「AI設定」でデフォルトのプロバイダーを選び、そのキーを入力すると、端末のKeychainに
  安全に保存されます。画像の生成（ファンタジー地図・地図のアップデート）はOpenAI・Googleのみ対応です。
- （任意）`Config/Secrets.xcconfig` の `OPENAI_API_KEY_DEFAULT` に設定すると、
  初回起動時のOpenAI用デフォルト値として使われます（開発・検証用途を想定）。

### 1-4. Firebase（Web連携）のセットアップ

Web（`map.ktrips.net`）で「自分のマップ」を見られるようにするには、Firebaseの設定が必要です。
不要であればスキップしても、iOSアプリ単体（ローカル保存のみ）は動作します。

1. [Firebase Console](https://console.firebase.google.com/) で新しいプロジェクトを作成します。
2. 「Authentication」→「Sign-in method」で **Google** プロバイダを有効化します。
   - GoogleサインインはFirebaseプロジェクト自身のOAuthクライアントを自動的に使うため、
     追加のキー発行は不要です。「有効にする」→サポートメールを選択→保存、のみで使えるようになります。
   - iOS側で使うには、後述の「1-4-1. iOSでGoogleサインインを使うための追加設定」も行ってください。
3. 「Firestore Database」を作成します（本番モードでOK。ルールは後述のものをデプロイします）。
3-1. 「Storage」を開き、「開始する（Get started）」でStorageバケットを作成します
   （御朱印・投稿写真の画像本体を保存するために必要です）。**バケットのリージョンは
   後から変更できない**ため、利用者に近いリージョン（例: `asia-northeast1`）を選んでください。
   このバケットを作成しないまま`firebase deploy`でStorageルールをデプロイしようとすると、
   `Firebase Storage has not been set up on project ...` というエラーで失敗します。
4. 「プロジェクトの設定」→「マイアプリ」で **iOSアプリ** を追加します。
   - Bundle ID には `project.yml` の `PRODUCT_BUNDLE_IDENTIFIER`（既定値 `com.komap.Komap`）を入力。
   - ダウンロードした `GoogleService-Info.plist` を `Komap/Resources/GoogleService-Info.plist`
     に配置してください（このファイルは`.gitignore`済みで、公開リポジトリにはコミットされません）。
5. 同じFirebaseプロジェクトに **Webアプリ** も追加し、表示された設定値を
   `web/.env` に設定します（Part 2を参照）。
6. Firebase CLIをインストールし、Firestoreのセキュリティルールをデプロイします。

> **注記: Apple Sign-inについて**
> このアプリはSign in with Appleには対応していません。Sign in with Appleの
> Capabilityは、無料のApple ID（Personal Team）では使用できず、有料のApple
> Developer Program（年間$99）への登録が必須のためです。Google
> サインインはこの制約がなく、無料のApple IDでも問題なく使えます。
> 有料のDeveloper Programに登録済みで、Apple Sign-inも追加したい場合は、
> `project.yml` の `Komap` ターゲットに以下の `entitlements` セクションを追加し、
> `Komap/Services/AuthService.swift` にApple版のサインイン処理
> （`ASAuthorizationController` を使ったフロー）を実装してください。
>
> ```yaml
> entitlements:
>   path: Komap/Komap.entitlements
>   properties:
>     com.apple.developer.applesignin:
>       - Default
> ```

```bash
npm install -g firebase-tools
firebase login
# .firebaserc の "YOUR_FIREBASE_PROJECT_ID" を実際のプロジェクトIDに書き換えてから:
firebase deploy --only firestore:rules,storage
```

> Storageルールのデプロイ対象は `storage:rules` ではなく `storage` を指定してください。
> このプロジェクトのようにStorageバケットが1つだけの構成では、`storage:rules`は
> `Could not find rules for the following storage targets: rules` というエラーで
> 失敗します（`storage:rules`は`firebase.json`で複数バケットをtarget指定している
> 構成向けの書き方です）。また、上記の手順3-1でStorageバケットを作成する前に
> このコマンドを実行すると失敗します。

> `firebase/firestore.rules` は「自分の `users/{uid}/places` `stamps` `walkRoutes`
> `photoPosts` 配下のみ読み書き可能、`sharedTrips`（みんなの時空旅）はサインインしていれば
> 誰でも閲覧可・書き込みは本人のみ」というルールです。iOSアプリ・Webアプリはどちらも
> このルールの下で、同じFirebase Authenticationの `uid` を使ってアクセスします。

### 1-4-1. iOSでGoogleサインインを使うための追加設定

上記手順で `GoogleService-Info.plist` を配置していれば、GoogleサインインのクライアントID
自体は自動的に読み込まれます。ただし、認証完了後にアプリへ戻ってくるためのURL Schemeを
別途設定する必要があります。

1. 配置した `GoogleService-Info.plist` を開き、`REVERSED_CLIENT_ID` の値
   （`com.googleusercontent.apps.` から始まる文字列）をコピーします。
2. `Config/Secrets.xcconfig` の `GOOGLE_REVERSED_CLIENT_ID` に、コピーした値を貼り付けます。

```
GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.xxxxxxxxxxxx-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

3. `xcodegen generate` を再実行して、Info.plistのURL Schemeに反映してください。

> この値を設定しないと、Googleサインインのボタンを押してもアプリに認証結果が
> 返ってこず、サインインが完了しません。

### 1-5. プロジェクトの生成とビルド

```bash
cd kmap
xcodegen generate
open Komap.xcodeproj
```

Xcodeが開いたら、Signing & Capabilities でご自身のDevelopment Teamを選択し、
シミュレータまたは実機を選んで実行してください（Googleサインインはシミュレータでも
ブラウザ経由でサインインできます）。

`project.yml` を変更した場合は、再度 `xcodegen generate` を実行してください。

### 1-6. App Store Connectへのアップロード（Archive）

TestFlight・App Storeに出すビルドは、次の手順で作ります（Xcodeに登録したApple IDでサインインしている必要があります）。

1. `project.yml` の `CURRENT_PROJECT_VERSION`（Komap と Komap Watch App の両方）を、前回より大きい数字に上げる（例: 35 → 36）。`MARKETING_VERSION` は表示用のバージョン（例: 1.0）。
2. `xcodegen generate` でプロジェクトを再生成する。
3. Xcodeを更新した直後などにArchiveが「license agreements」のエラーで止まる時は、一度だけ次を実行する（対話が必要なため、ターミナルで実行）。
   ```bash
   sudo xcodebuild -license accept
   ```
4. Archiveを作る。
   ```bash
   xcodebuild archive -project Komap.xcodeproj -scheme Komap -configuration Release \
     -destination 'generic/platform=iOS' -archivePath /tmp/Komap.xcarchive -allowProvisioningUpdates
   ```
5. エクスポート設定（`/tmp/KomapExportOptions.plist`。リポジトリには含めない）を次の内容で作り、App Store Connectへアップロードする。
   ```xml
   <dict>
     <key>method</key><string>app-store-connect</string>
     <key>destination</key><string>upload</string>
     <key>teamID</key><string>N5H836M425</string>
     <key>signingStyle</key><string>automatic</string>
     <key>uploadSymbols</key><true/>
     <key>manageAppVersionAndBuildNumber</key><false/>
   </dict>
   ```
   ```bash
   xcodebuild -exportArchive -archivePath /tmp/Komap.xcarchive -exportPath /tmp/KomapExport \
     -exportOptionsPlist /tmp/KomapExportOptions.plist -allowProvisioningUpdates
   ```
6. 変更をコミットして`main`にpushする（`project.yml`だけの変更はWebの自動デプロイの対象外）。

アップロード後、App Store Connectで処理が終わると TestFlight にビルドが出ます。
`FirebaseFirestoreInternal`・`absl`・`grpc`・`grpcpp`・`openssl_grpc` の dSYM が無いという警告が出ることがありますが、アップロード自体は成功します（Firebase側のシンボルのため、クラッシュログの解析で一部が読めない場合があります）。

完了後は`/tmp`の Archive・エクスポート先を削除してかまいません。

---

## Part 2: Webアプリ（map.ktrips.net）のセットアップ

Webアプリは `web/` ディレクトリにあります。iOSアプリと同じFirebaseプロジェクトの
Firestoreを読むことで、「自分のマップ」をブラウザからも閲覧できます。

> 今回作成したのはWebアプリのコードとFirebase設定ファイルのみです。
> 実際に `map.ktrips.net` というドメインで公開するには、Firebase Hostingへのデプロイと
> ドメインのDNS設定をご自身のFirebase/ドメイン管理アカウントで行ってください。

### 2-1. 環境変数の設定

```bash
cd web
npm install
cp .env.example .env
```

`.env` を開き、Firebase Console の「プロジェクトの設定」→「マイアプリ」→Web アプリで
表示される値と、Web用に発行したGoogle Maps APIキー（JavaScript API有効化、
HTTPリファラーを `map.ktrips.net` や `localhost` に制限したもの）を設定してください。

```
VITE_FIREBASE_API_KEY=...
VITE_FIREBASE_AUTH_DOMAIN=...
VITE_FIREBASE_PROJECT_ID=...
VITE_FIREBASE_STORAGE_BUCKET=...
VITE_FIREBASE_MESSAGING_SENDER_ID=...
VITE_FIREBASE_APP_ID=...
VITE_GOOGLE_MAPS_API_KEY=...
```

### 2-2. ローカルで動作確認

```bash
npm run dev
```

表示されたローカルアドレス（既定では `http://localhost:5173/`）をブラウザで開いてください。
iOSアプリで使ったのと同じGoogleアカウントでサインインすると、
iOS側で保存した地点がリアルタイムに表示されます。

### 2-3. 本番公開（map.ktrips.net）へのデプロイ

```bash
cd web
npm run build
cd ..
firebase deploy --only hosting
```

デプロイ後、Firebase Console の「Hosting」→「カスタムドメインを追加」で
`map.ktrips.net` を接続し、案内されるDNSレコード（TXT/A等）をドメインのDNS設定に
追加してください。有効化されるまで数分〜数十分かかることがあります。

GoogleサインインはWeb上では追加設定なしで動作します（Firebase Consoleで
Googleプロバイダを有効化するだけです）。ただし本番ドメイン（`map.ktrips.net`）を
Firebase Authenticationの「承認済みドメイン」に追加しておく必要があります
（Authentication → Settings → Authorized domains）。カスタムドメインを複数接続した場合は、
それぞれをこの承認済みドメインに追加してください。

### 2-4. GitHub Actionsでの自動デプロイ

`web/**`・`firebase.json`・`firebase/**` を変更して`main`ブランチにpushすると、
`.github/workflows/deploy-web.yml` が自動的にWebアプリをビルドし、Firebase Hosting と
Firestore/Storageルールへデプロイします（手動で`workflow_dispatch`から実行することも可能）。

利用するには、GitHubリポジトリの Settings → Secrets and variables → Actions に、
以下のRepository secretsを登録してください。

| Secret名 | 内容 |
|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | デプロイ用サービスアカウントのJSONキー（下記手順で発行） |
| `VITE_FIREBASE_API_KEY` 他 `VITE_FIREBASE_*` | `web/.env` と同じ値（2-1を参照） |
| `VITE_GOOGLE_MAPS_API_KEY` | `web/.env` と同じ値 |

サービスアカウントは、Hosting・Firestore/Storageルールのデプロイだけができる最小権限で
発行することを推奨します。`roles/firebasestorage.admin`が無いと、Storageルールの
デプロイだけが `Deploy to Firebase Hosting + Firestore/Storage rules` ステップで
失敗します（Hosting・Firestoreは成功するため気づきにくい点に注意してください）。

```bash
gcloud iam service-accounts create github-actions-deploy \
  --project=YOUR_FIREBASE_PROJECT_ID \
  --display-name="GitHub Actions (Firebase deploy)"

for role in roles/firebasehosting.admin roles/firebaserules.admin roles/firebasestorage.admin roles/datastore.indexAdmin; do
  gcloud projects add-iam-policy-binding YOUR_FIREBASE_PROJECT_ID \
    --member="serviceAccount:github-actions-deploy@YOUR_FIREBASE_PROJECT_ID.iam.gserviceaccount.com" \
    --role="$role"
done

gcloud iam service-accounts keys create github-actions-deploy-key.json \
  --iam-account=github-actions-deploy@YOUR_FIREBASE_PROJECT_ID.iam.gserviceaccount.com
```

発行した `github-actions-deploy-key.json` の**中身**（JSON全体）を `FIREBASE_SERVICE_ACCOUNT`
シークレットに貼り付けたら、ローカルのキーファイルは削除してください。漏洩した場合は
`gcloud iam service-accounts keys delete` で失効できます。

### 2-4-1. いいね・コメントの件数（Cloud Functions）

公開中の時空旅（`sharedTrips/{id}`）の`likeCount`・`commentCount`は、いいね・コメントが増減するたびに
Cloud Functions（`syncTripLikeCount`・`syncTripCommentCount`）が数え直して書き込みます。Firestoreの
データベースが米国のマルチリージョン（nam5）にあるため、この2つだけus-central1に置いています。
GitHub Actionsでは配置されないため、変更した時は手動で配置します。

```
firebase deploy --only functions:syncTripLikeCount,functions:syncTripCommentCount --project komapprj
```

### 2-5. Googleサインイン時のTestFlight自動招待（Cloud Functions）

Web版でGoogleサインインすると、そのメールアドレス宛にTestFlightの外部テスト招待が
自動送信されるようになっています（`functions/src/index.ts` の `requestTestFlightInvite`）。
初回サインイン時に一度だけ送信され、以降は`testflightInvites/{email}` (Firestore) を見て
重複送信しません。

**前提条件**（すべて揃っていないと動作しません）:
- Firebaseプロジェクトが **Blazeプラン**（従量課金）であること（外部API通信にはCloud
  FunctionsのBlazeプランが必須）
- App Store Connectで対象アプリの**外部テスターグループ**が作成済みで、External Beta App
  Reviewを通過していること（このグループに追加されたテスターへ実際に招待メールが飛ぶ）
- App Store Connect API キー（Issuer ID・Key ID・`.p8`秘密鍵）を発行済みであること
  （App Store Connect → ユーザとアクセス → 統合 → App Store Connect API）

**セットアップ手順**:

```bash
cd functions
npm install
```

Cloud Functionsのシークレットとして、以下4つを登録します（値はGoogle Secret Managerに
保存され、リポジトリには一切残りません）。

```bash
firebase functions:secrets:set APPSTORE_CONNECT_ISSUER_ID
firebase functions:secrets:set APPSTORE_CONNECT_KEY_ID
# .p8ファイルの中身をそのまま貼り付ける（改行はそのままでOK）
firebase functions:secrets:set APPSTORE_CONNECT_PRIVATE_KEY
# App Store Connect > TestFlight > 対象の外部テスターグループのURLに含まれるID
firebase functions:secrets:set APPSTORE_CONNECT_BETA_GROUP_ID
```

デプロイ:

```bash
firebase deploy --only functions
```

デプロイ後、Web版で新しいGoogleアカウントを使ってサインインすると、そのメール宛に
Appleから「TestFlightでKomapをテストするよう招待されました」というメールが届きます。
送信状況は `firebase functions:log` で確認できます。

### 2-6. Komap Plus（サブスクリプション）

無料版と Plus の違いは、アプリの「設定」→「Komap Plus」の比較ページ（`PlusComparisonView`）に
まとめている。比較ページは、次の場面でも開く。

- 地図画面の写真投稿ボタン、御朱印・投稿写真の「写真を追加／変更」「連携カメラ」（写真の追加は Plus のみ）
- 無料の3か所を使い切った後に、まだ詳細を作っていない場所の詳細を開いた時
- 無料の1本を使い切った後に、別の旅の動画を作ろうとした時
- AIの旅日記を作ろうとした時（旅日記の作成は Plus のみ。作成済みの旅日記は無料でも読める）
- 初めて旅を保存した時（一度だけ）

無料で使った場所・旅はKeychainに記録し（`PlusFreeUsage`）、アプリを入れ直しても回数は戻らない。
一度作った場所の詳細・旅の動画は、無料でもいつでも見返せる。

管理者（`kenichiyoshida13@gmail.com`）でサインインしている間は、購入しなくても Plus として扱う
（iOS: `PlusStore.isAdminGrant`、Web の Kindle本の全文: `getKindleFullText` がFirebase Authの検証済みメールで判定。
アドレスは `AuthService.adminEmail`・`functions/src/adminEmail.ts`）。

管理者は、Webの右上のアカウントメニュー →「管理者レポート」の「Komap Plus のプロモユーザー」で、
購入しなくても Plus を使える人をメールアドレスで登録・削除できる（Firestore の `plusPromoUsers/{小文字のメールアドレス}`）。
登録・削除・一覧は管理者だけ、本人は自分が登録されているかだけを読める（`firebase/firestore.rules`）。
iOSアプリはサインイン・起動時に確かめ（`PlusStore.isPromoGrant`）、Webの Kindle本の全文は `getKindleFullText` が同じ判定をする。

**App Store Connect の設定**

1. サブスクリプショングループ「Komap Plus」を作り、次の2つを登録する。
   - `com.komap.Komap.plus.monthly`（1か月、480円）
   - `com.komap.Komap.plus.yearly`（1年、3,800円）
2. 初回登録向けに、両方へ「無料トライアル 7日間」の導入オファーを設定する（比較ページのボタンが「7日間無料で試す」になる）。
3. 「ユーザとアクセス」→「統合」→「App内課金」でキーを発行し、Cloud Functions のシークレットに登録する
   （TestFlight招待の App Store Connect APIキーとは別の種類。発行者IDは共通の`APPSTORE_CONNECT_ISSUER_ID`を使う）。

```bash
firebase functions:secrets:set APPSTORE_IAP_KEY_ID        # 例: 2X9R4HXF34
firebase functions:secrets:set APPSTORE_IAP_PRIVATE_KEY   # .p8ファイルの中身を貼り付け
```

**購入を試す**

- Xcodeから実行した時は、スキームに設定した `Config/Komap.storekit`（ローカルの商品）で購入できる。
  App Store Connectの設定がまだでも試せる（Xcodeの「Debug」→「StoreKit」→「Manage Transactions」で購入の取り消し・更新も試せる）。
- TestFlight・App Storeのビルドは、App Store Connectの商品を使う。商品が「提出準備完了」になっていない、
  または「ビジネス」の有料App契約が有効でないと、商品を取得できず比較ページに「プランの情報を取得できませんでした」と出る。

**Web版の Kindle本の全文**

- 誰でも、`web/public/kindle-preview.md`（冒頭約10ページ）を読める。
- Plus の人がWebにサインインすると、Cloud Function `getKindleFullText` が購入状態を確かめてから、
  Storage の `premium/kindle-full.md` を返す（このパスはブラウザから直接は読めない）。
- アプリからは `https://komap.ktrips.net/?book=1` を開くと、最初からKindle原稿が開く。
- 購入状態は、アプリが購入・復元・起動時に Cloud Function `syncPlusEntitlement` へ取引IDを送り、
  サーバーが App Store Server API に問い合わせて `entitlements/{uid}` に記録する。有効期限が過ぎていれば、
  Webで開いた時にもう一度 Apple に確かめるので、自動更新された分はアプリを開かなくても反映される。

全文のアップロードとデプロイ:

```bash
scripts/upload-kindle-full-text.sh   # private/kindle/GeoGameAppWithGoogleMap.md を premium/kindle-full.md へ
firebase deploy --only functions
```

---

## 古地図データについて（重要な注意）

同梱している古地図は、大きく次の種類に分かれます（いずれも `catalog/old_maps.json` で定義し、
iOSの `OldMapCatalog`・Webの `oldMapCatalog.ts` のデータはそこから生成）。画像はJPEGで、iOSは
`Komap/Resources/Assets.xcassets`、Webは `web/public/old-maps/` に置いています。

- **イラスト画像**（江戸城周辺・浅草周辺）: このサンプルアプリのために生成した
  **古地図"風"のイラスト**で、実際の歴史史料をスキャンしたものではありません。
  「江戸城周辺（安政期）」には、もともと別の古地図だった「九段下・千鳥ヶ淵（靖国神社周辺）」
  「霞ヶ関・虎ノ門（大名屋敷と社寺）」のチェックポイントも統合済みで、南側に少し範囲を
  広げています（画像自体は変わらないため、南端付近はやや引き伸ばされた表示になります）。
- **実在の歴史地図**（本郷・谷中・上野（明治の文豪）／日本橋・神田明神／銀座・歌舞伎座／芝／神田／
  東海道／中山道／松尾芭蕉ゆかりの地／明治神宮・表参道、および「五色不動めぐり」）:
  「1891 Meiji Map of Tokyo or Edo, Japan」
  （Geographicus発行、1931年より前の発行につきパブリックドメイン。出典: Wikimedia Commons）
  の実画像（フル解像度3500×2610pxの原本）を、エリアごとに切り出す、または広域のまま
  使ったものです。位置合わせは地図上の目印（不忍池・皇居のお堀等）を基準に手作業で
  行った概算で、史料的に厳密な測量座標ではありません。「五色不動めぐり」は、専用に
  切り出した画像を用意せず広域画像をそのまま使い回しているテーマ別ルートで、旧東京市の
  外側にあたる地域（目黒・世田谷・品川区南部など）も含む広域表示のため、地図の密度が粗く、
  位置合わせもより概算になります。「東海道」「中山道」「松尾芭蕉ゆかりの地」「明治神宮・
  表参道」は、同じ原本から専用に切り出した画像（それぞれ日本橋〜京橋・新橋、
  本郷〜小石川・巣鴨、深川〜浅草・本所、原宿・代々木一帯にかけてのエリア）を使っていますが、
  原本の解像度・記載範囲の都合上、品川宿・板橋宿・千住といった各街道の終点そのものまでは
  画像に収まっていません（チェックポイント自体は現在地の緯度経度に正しく配置されるため、
  御朱印機能自体には影響しません）。「松尾芭蕉ゆかりの地」は画像自体が正方形（内容は横幅の
  半分弱で左右が余白）のため、位置合わせ座標の東西の範囲を余白比率に合わせて正方形になる
  まで広げ、`GMSGroundOverlay`による縦方向への引き伸ばしを防いでいます。なお
  「明治神宮・表参道」は、明治神宮の鎮座
  （1920年）より前の1891年の地図のため、神社そのものは描かれておらず、その前身にあたる
  代々木御料地・青山練兵場一帯が写っています。「本郷・谷中・上野」は、もともと別の古地図
  だった「上野（寛永寺・不忍池周辺）」を統合済みで、東側に少し範囲を広げています。
  「銀座・歌舞伎座」は当初、自作のオリジナル「古地図風」イラストでしたが、
  日本橋・神田明神と同じこの実測図（画像自体が銀座・築地周辺まで含む範囲で
  撮影・位置合わせされている）を使うよう変更し、南側（浜離宮・大門）まで範囲を広げて
  同じ画像・位置合わせを使い回しています。
- **現在の地図から加工した「古地図風」画像**（赤坂・紀尾井町／麻布・六本木／
  大山街道〈赤坂〜二子玉川〉／神楽坂・早稲田）:
  実際の歴史史料ではなく、現在の地図から作成した画像に
  セピア調のフィルター（減彩・セピア変換・ビネット・粒状ノイズ）をかけて古地図"風"に
  加工したものです。「赤坂・紀尾井町」「麻布・六本木」は、アプリ内の現在の地図
  （チェックポイントのピン付き）のスクリーンショットから、ピンアイコン類をOpenCVの
  [inpaint](https://docs.opencv.org/)で除去した上でフィルターをかけています。
  「大山街道」「神楽坂・早稲田」は、
  [OpenStreetMap](https://www.openstreetmap.org/copyright)のタイル画像
  （© OpenStreetMapコントリビューター、ODbL）をそのまま結合してフィルターをかけたもので、
  ピン等が写り込んでいないためinpaintは行っていません。位置合わせ座標は、画像に写っている
  実在の駅・交差点（四ツ谷・青山一丁目・麻布十番など）の緯度経度、またはOpenStreetMapタイル
  座標から正確に算出しています。
- **Asia・America向けのオリジナル古地図**（北京／西安／ラサ／アンコール／デリー／イスファハーン／エルサレム、
  ボストン／ニューヨーク／メキシコシティ／クスコ／ブエノスアイレス）: Europeと同じくOpenStreetMapのデータから、
  中国の清代の都城図（回紋の縁取り・朱印・紫禁城）、チベットの祈祷旗の五色と法輪、クメールの蓮弁、ムガルの
  多弁アーチ、ペルシャのタイルの八芒星、中世の聖都図、18世紀の英国の都市図、アステカの階段雷文と太陽の石、
  インカの織物文様（トカプ）と太陽、アルゼンチンの五月の太陽、といった各地域の様式で描いたオリジナル画像
  （`scripts/global_maps/render_world.py`）。チェックポイントは各5箇所。中国の都市は端末のGPSと同じ
  世界測地系（WGS84）で描き、地図に置く時だけ中国国内のGoogleマップの座標系（GCJ-02）に変換して背景に合わせる（`MapDisplayCoordinate`・`mapDisplayCoordinate.ts`。御朱印の判定などのデータはWGS84のまま）
- **Europe向けのオリジナル古地図イラスト**（アムステルダム／ヘルシンキ／ストックホルム／タリン）:
  実際の歴史史料ではなく、OpenStreetMapの現在の地図データ（海岸線・水面・運河・通り・建物・城壁）を
  もとに、各国の古地図の様式で描き直したこのアプリ用のオリジナル画像です（© OpenStreetMap contributors、
  ODbL。画像の右下に出典を記載）。ヘルシンキはフィンランドのナショナル・ロマンティシズム（カレリア刺繍風の
  縁取りと松の森）、ストックホルムはスウェーデンのバロック（三つの王冠と、ファールン赤・黄土色の家並み）、
  アムステルダムはオランダ黄金時代の手彩色銅版画（市松の縁取り・帆船・市章の三つのX）、タリンはハンザ都市
  レヴァル（城壁の内側だけ赤い瓦屋根で描く）の様式。題名の枠と方位記号は、チェックポイントを隠さない
  海の上などへ自動で配置する。作り直しは`scripts/global_maps/`の`fetch.py`（地図データの取得）→
  `render.py`（描画）で行う（西ヨーロッパ・小説の舞台・Asia・Americaは`render_world.py`。描いた画像は
  `install_images.py <名前>`でiOSのアセットとWebの`public/old-maps`にJPEGで置く）。チェックポイントは各8箇所
  （例: ダム広場・新教会／元老院広場・トゥオミオ教会／ストールシルカン／トームペア など）。
  iOS・Webとも`catalog/*.json`から生成した同じIDを使い、Firestoreの御朱印データを相互に参照できるようにしています。
- **アニメ・映画聖地巡礼向けのファンタジー地図画像**（「君の名は。」聖地巡礼／ジブリ映画の聖地巡り／
  東京トイレット（Perfect Days））:
  史実の古地図・現在の地図のセピア加工とは区別するため、深緑〜クリーム〜淡い金の配色・
  紙の質感・雲や木のシルエット・コンパスローズ・二重線の縁飾りを加えた、特定の作品の
  キャラクター・場面は再現しない汎用の冒険地図風デザインに加工したものです（元はOpenStreetMap
  のタイル画像。ただし「東京トイレット」は実在の道路データも使わない完全な自作イラスト）。
  「君の名は。聖地巡礼」は須賀神社・四ツ谷駅・ドコモタワー・バスタ新宿・
  カフェ ラ・ボエム（新宿御苑店）・SHIBUYA TSUTAYAを、「ジブリ映画の聖地巡り」は
  三鷹の森ジブリ美術館・井の頭恩賜公園・江戸東京たてもの園（千と千尋の神隠しの参考地）・
  聖蹟桜ヶ丘（耳をすませばの舞台）・日テレ大時計（宮崎駿デザイン）を、「東京トイレット」は
  映画『PERFECT DAYS』の舞台としても知られる、渋谷区内の公共トイレプロジェクト
  「THE TOKYO TOILET」の15施設（タコ公園のイカトイレ・森のコミチ・ザ・ハウスなど）を
  チェックポイントとした、現代の聖地巡礼スポット集です。

いずれの画像も、設定している緯度経度の位置合わせ座標
（`catalog/old_maps.json` の `southWest` / `northEast`）は、現在の地理に大まかに合わせた
**仮の値**です。

> **注記（古地図選択メニューについて）**: `OldMapCatalog.all` の件数が増えた結果、
> 以前はSwiftUIの `Menu` にそのまま並べていた選択肢が、iOS側の表示可能件数を超えた分を
> スクロールもできないまま黙って表示しなくなる問題が起きたことがある。そのため選択UIは
> `.sheet` + `List`（`OldMapPickerSheet`、`Komap/Views/Map/OverlayControlPanel.swift`）に
> しており、`OldMapCatalog` に何件追加してもスクロールで必ず選べる。今後古地図を追加する際も
> `Menu` へ戻さないよう注意する。一覧は「旧跡・名所巡り」「街道巡り」「アニメ・映画聖地巡礼」
> 「旧市街巡り」（Europe）「古都・聖地巡り」（Asia）「歴史地区巡り」（America）に分け、選んでいるリージョンの
> 分類だけを出しており（`OldMapCatalog.Category` / `OldMapCatalog.category(of:)`）、
> 新しい古地図を追加する際は `catalog/old_maps.json` の `category` に分類を書くこと。

> **注記（古地図の画像サイズについて）**: Google Maps SDKにはグラウンドオーバーレイ用の
> テクスチャアトラスの上限があり、フル解像度の大きな画像のまま古地図を何度も切り替えると、
> ある地点から先の古地図が真っ白・あるいは一部だけしか描画されなくなることがある
> （`GoogleMapRepresentable.swift` 内のコメント参照）。単体選択時も
> `downsampledForSingleOverlay`（最長辺1600px）で縮小してから使うようにしているため、
> 新しい古地図画像を追加する場合も、この縮小処理を経由するパスを通すこと。

実際の史料に基づく古地図を使いたい場合は、次の手順で入れ替えてください。

1. 実際の古地図画像（できれば矩形に近い形でトリミング済みのもの）をJPEGで用意する。
2. `Komap/Resources/Assets.xcassets` 内に新しいImage Setを追加し、画像を登録する
   （Webでも表示する場合は `web/public/old-maps/` にも置く）。
3. `catalog/old_maps.json` の `maps` に、ID・画像名（`imageAssetName`・`webImage`）・時代・タイトル・分類
   （`category`）と、画像の南西端・北東端の緯度経度（できるだけ正確に位置合わせしたもの）を追加する。
   チェックポイントは `catalog/historic_sites.json` に `overlayMapID` を付けて追加する。
4. `node scripts/generate-catalog.mjs` を実行すると、iOS（`Komap/Models/Generated/`）と
   Web（`web/src/lib/generated/`）のデータが作り直され、アプリ・Webの両方で選べるようになる
   （生成したファイルは直接編集しない。生成し忘れはCIの `catalog-sync.yml` で検出される）。

## iOSアプリのプロジェクト構成

```
Komap/
  App/
    KomapApp.swift             # アプリのエントリーポイント（Google Maps / Firebase初期化）
  Models/
    SavedPlace.swift            # SwiftDataモデル（保存した地点・物語）
    WalkRoute.swift              # SwiftDataモデル（歩いた時間旅・軌跡）
    CollectedStamp.swift         # SwiftDataモデル（獲得した御朱印）
    WalkPhotoPost.swift          # SwiftDataモデル（投稿写真・ポイント）
    HistoricalOverlayMap.swift  # 古地図カタログ（分類・リージョン・統合済みIDの解決）
    HistoricSite.swift           # 古地図ごとの史跡チェックポイント
    Generated/                   # catalog/*.json から生成した古地図・チェックポイントのデータ（直接編集しない）
    TappedPoint.swift
  Services/
    LocationManager.swift       # 現在地・徒歩ルートの記録
    AIClient.swift              # デフォルトのAIプロバイダー（OpenAI/Google/Anthropic）へのテキスト・画像生成の共通クライアント
    AIHistoryService.swift      # AIで物語を生成
    TravelJournalService.swift  # AIで時間旅の記録から旅日記を生成
    KeychainStore.swift         # APIキーの安全な保存
    SecretsConfig.swift         # APIキーの読み込み口
    AuthService.swift           # Googleサインイン → Firebase Auth
    SyncService.swift           # Firestoreへの同期（地点・御朱印・時間旅・旅日記）
    WatchConnectivityManager.swift # Apple Watchとのコマンド・状態のやり取り
    OldMapSearchService.swift    # AI + 国立国会図書館/Wikimedia Commonsで新しい古地図を探す・作る（範囲の限定・ファンタジー地図）
    CustomOverlayMapStore.swift  # 追加した古地図（画像・ポイント・公開範囲）の端末内保存
    OverlayOverrideStore.swift   # 管理者による同梱の古地図の名前・画像の変更（上書き）の端末内保存
    AdminCheckpointCloud.swift   # 管理者が追加・非表示にした同梱の古地図のポイントのクラウド同期（adminCheckpoints）
    OverlayMapShareService.swift # 追加した古地図のクラウド公開・取り込み（sharedOverlayMaps）
    TripVideoRenderer.swift      # 軌跡・写真から旅の動画（MP4）を書き出す
    TripVideoStore.swift         # 作った旅の動画の端末内保存
  Views/
    RootView.swift
    Map/                         # マップ画面・古地図オーバーレイ・古地図選択/詳細/編集/検索・みんなの古地図
    Shared/                      # 共通部品（カメラ、写真詳細のボタン行など）
    SavedPlaces/                 # 保存済み地点・時間旅の一覧・詳細
    MyTimeTrip/                  # 「My Trips」タブ（時間旅・御朱印・写真・物語）
    Stamps/                      # 御朱印のチェックイン画面・Europeの紋章風バッジ
    Settings/                    # APIキー設定・Googleサインイン
  Resources/
    Assets.xcassets              # 古地図画像・アプリアイコンなどのアセット
    Info.plist                   # xcodegenが project.yml から自動生成（コミット対象外）
    GoogleService-Info.plist     # 各自のFirebase設定（要配置・コミット対象外）
Komap Watch App/
  ContentView.swift              # Watch単体の記録UI（スタート/一時停止/完了・保存確認）
  WatchSessionManager.swift      # Watch単体のGPS記録 + iPhoneとの連携
  WatchWorkoutLocationTracker.swift # HealthKitワークアウトセッション経由の位置情報取得
```

## 既知の制約・今後の拡張候補

- 古地図の位置合わせはサンプル用の仮座標です（上記「古地図データについて」を参照）。
- Google MapsのAPIキーはアプリ内からは変更できません（ビルド時のxcconfigのみ）。
  実運用では課金設定・APIキーの制限（Bundle ID制限など）も併せて設定してください。
- AIの物語生成・旅日記生成・古地図検索は、選んだプロバイダーのAPIキーが必要で、通信環境とAPI利用料が発生します。
- 管理者による同梱の古地図の名前・画像の変更は、その端末内の「上書き」で、他のユーザーには配られません
  （全員に反映するには、クラウドから配る仕組みが別途必要）。ポイントの追加・削除は`adminCheckpoints`で全員に配られます。
- 「みんなの古地図」「旅の動画のリンク」を使うにはFirebaseの設定とサインインが必要で、
  `sharedOverlayMaps`のルールはデプロイが必要です。
- Firebase未設定のままでもiOSアプリは起動できますが、クラウド同期・Web連携・
  Googleサインインは利用できません（設定タブにその旨のメッセージが表示されます）。
- Sign in with Appleは未対応です（無料のApple IDでは使えないため。上記1-4の注記を参照）。
- Webアプリの「時空旅」タブは、サインイン後は自分の記録と他ユーザーが公開した
  時空旅の両方を一覧できます（距離・時間・歩数などの詳細、選択した時間旅の
  地図（軌跡）・投稿写真・御朱印も表示）。未サインインの訪問者向けには、
  同じ公開データをWeb公開ページ（`komap.ktrips.net`）でも閲覧できます。
- `catalog/old_maps.json` にエントリを追加して `node scripts/generate-catalog.mjs` を実行するだけで、
  iOS・Webの両方で選べる古地図を拡張できます。
