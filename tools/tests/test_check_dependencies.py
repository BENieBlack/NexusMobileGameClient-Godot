"""check_dependencies.py のテスト。一時ディレクトリに最小の新構成ツリーを作って検査する。

流れ（各テスト共通）:
  1. 一時ディレクトリに project.godot と .gd ファイルを書いて、小さなプロジェクトを作る
  2. check_dependencies.run_check（または main）を実行する
  3. 出た違反のルール ID（D1 など）が期待と一致するか確かめる

構成:
  CleanTree : 正しい構成・対象外・除去処理で「違反が出ないこと」を守る（誤検出の防止）
  Rules     : ルール ID ごとに「違反が出ること」を守る（検出漏れの防止）。
              同じ Rules の中に、各ルールの「許可される側」のテストも置いて境界を固定する
  Pending   : 許可リスト方式の規則（P3・U1・U2・H1・V1・V2・F1）と許可リストの読み込み。
              各規則に「違反を検出する・件数が一致すれば通る・多ければ失敗・少なければ失敗・
              コメントと文字列の中は誤検知しない」を置く

実行: python3 -m unittest discover -s tools/tests（make check-deps が先に実行する）
"""
import os
import sys
import tempfile
import unittest

# tools/ は Python パッケージではないので、1 つ上のディレクトリを探索パスに足して直接 import する
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import check_dependencies as cd  # noqa: E402


class Case(unittest.TestCase):
    """テスト共通の道具。テストごとに空の一時ディレクトリを root として用意し、終了時に消す。"""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = self._tmp.name
        self.addCleanup(self._tmp.cleanup)

    def write(self, rel, text):
        """root からの相対パス rel に text を書く（途中のディレクトリも作る）。"""
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    def project(self, autoloads=""):
        """project.godot を作る。autoloads は [autoload] 節の中身（例: 'AppContext="*res://app/app_context.gd"\\n'）。"""
        self.write("project.godot", "[autoload]\n\n" + autoloads + "\n[display]\n")

    def rules(self):
        """検査して、出た違反のルール ID を重複なし・ソート済みで返す（assertIn 用）。"""
        return sorted(set(v.rule for v in cd.run_check(self.root).violations))

    def assert_rules(self, expected):
        """出た違反のルール ID の集合が expected と等しいことを確かめる。

        expected が [] なら「違反なし」。失敗時は違反の (パス, 行, ルール) を表示して原因を追えるようにする。
        件数でなく集合で比べるのは、同じルールが複数行で出ても 1 つのルールの検出として扱うため。
        """
        report = cd.run_check(self.root)
        self.assertEqual(sorted(expected), sorted(set(v.rule for v in report.violations)),
                         [(v.path, v.line, v.rule) for v in report.violations])


class CleanTree(Case):
    """違反が出てはいけないケース（誤検出の防止）。"""

    def test_valid_tree_passes(self):
        """前提: 3 層・コンテキスト間・master_data・core・オートロードの許可された参照だけで組んだツリー。
        期待: 違反 0 件。許可される参照を誤って違反にしない（誤検出の防止）。
        この 1 本が通ることで、各ルールが「許可側」を壊していないことを広く確かめる。"""
        self.project('AppContext="*res://app/app_context.gd"\nEventBus="*res://core/domain/event_bus.gd"\n')
        self.write("app/app_context.gd", "extends Node\nvar r := AuthApiRepository.new()\n")
        self.write("core/domain/result.gd", "class_name Result\nextends RefCounted\n")
        self.write("core/domain/event_bus.gd", "extends Node\n")
        self.write("core/data/http/api_client.gd", "class_name ApiClient\nextends RefCounted\nvar r: Result\n")
        self.write("core/presentation/toast.gd", "extends CanvasLayer\nfunc f(): EventBus.x()\n")
        self.write("master_data/domain/mst_repository.gd", "class_name MstRepository\nextends RefCounted\n")
        self.write("master_data/data/sqlite_mst_repository.gd",
                   "class_name SqliteMstRepository\nextends MstRepository\nvar c: ApiClient\n")
        self.write("contexts/auth/domain/repositories/auth_repository.gd",
                   "class_name AuthRepository\nextends RefCounted\nvar m: MstRepository\nvar r: Result\n")
        self.write("contexts/auth/domain/use_cases/authenticate_use_case.gd",
                   "class_name AuthenticateUseCase\nextends RefCounted\nvar r: AuthRepository\n")
        self.write("contexts/auth/data/repositories/auth_api_repository.gd",
                   "class_name AuthApiRepository\nextends AuthRepository\nvar c: ApiClient\n")
        self.write("contexts/login/domain/use_cases/login_use_case.gd",
                   "class_name LoginUseCase\nextends RefCounted\nvar a: AuthenticateUseCase\n")
        self.write("contexts/auth/presentation/title/title_presenter.gd",
                   'class_name TitlePresenter\nextends Control\n'
                   'const S = preload("res://contexts/auth/presentation/title/title.tscn")\n'
                   "func f():\n\tAppContext.x()\n\tSceneRouter.go()\n\tvar u: LoginUseCase\n\tvar a: AuthenticateUseCase\n\tvar r: Result\n")
        self.write("tests/unit/foo_test.gd", "extends GdUnitTestSuite\nvar a = AppContext\nvar b = AuthApiRepository\n")
        self.write("debug/x.gd", "extends Node\nvar a = AppContext\n")
        self.assert_rules([])

    def test_files_outside_check_dirs_are_skipped_and_counted(self):
        """前提: 検査対象外のトップディレクトリ（other/ extra/）に、本来なら違反になる内容（HTTPRequest）を持つファイルが 2 つある。
        期待: 違反は出ず、skipped が 2。対象外のディレクトリは検査せず、数だけ表示する。"""
        self.project()
        self.write("other/a.gd", "class_name Other\nextends Node\nvar x = HTTPRequest\n")
        self.write("extra/b/b.gd", "extends Node\n")
        report = cd.run_check(self.root)
        self.assertEqual([], report.violations)
        self.assertEqual(2, report.skipped)

    def test_comments_and_strings_are_ignored(self):
        """前提: domain のファイルで、禁止された語（HTTPRequest・get_tree・参照先の class_name）が
        コメント・文字列・三連引用符の中にだけある。
        期待: 違反 0 件。sanitize が除去できていないと、コメントを書いただけで誤検出になる。"""
        self.project()
        self.write("contexts/a/domain/x.gd",
                   '# HTTPRequest get_tree() FileAccess\nvar s := "HTTPRequest AuthApiRepository"\n'
                   'var t := """\nSceneTree\n"""\n')
        self.assert_rules([])

    def test_main_exit_codes(self):
        """前提: 空のプロジェクト、のちに domain が Node を継承するファイルを足したプロジェクト。
        期待: main の終了コードが 違反なし=0、違反あり=1。CI が失敗を検知できる前提を守る。"""
        self.project()
        self.assertEqual(0, cd.main(["--root", self.root]))
        self.write("contexts/a/domain/x.gd", "extends Node\n")
        self.assertEqual(1, cd.main(["--root", self.root]))


class Rules(Case):
    """ルール ID ごとの検出と、その許可側の境界を確かめる。

    setUp の部品（下の write）は、コンテキスト a・b と master_data・core の最小の登場人物。
    各テストはここに「違反するファイル」を 1 つ足し、期待するルールだけが出るかを見る。
    """

    def setUp(self):
        # 登場人物（名前はテスト本文で参照される）:
        #   AApiRepository / PPresenter : コンテキスト a の data / presentation
        #   BUseCase / BEntity          : コンテキスト b の domain/use_cases（公開）/ domain/entities（非公開）
        #   MData / MDom                : master_data の data / domain
        #   CData / CDom                : core の data / domain
        # オートロードは AppContext だけ（app/app_context.gd）
        super().setUp()
        self.project('AppContext="*res://app/app_context.gd"\n')
        self.write("app/app_context.gd", "extends Node\n")
        self.write("contexts/a/data/repositories/a_api_repository.gd",
                   "class_name AApiRepository\nextends RefCounted\n")
        self.write("contexts/a/presentation/p/p_presenter.gd", "class_name PPresenter\nextends Control\n")
        self.write("contexts/b/domain/use_cases/b_use_case.gd", "class_name BUseCase\nextends RefCounted\n")
        self.write("contexts/b/domain/entities/b_entity.gd", "class_name BEntity\nextends RefCounted\n")
        self.write("master_data/data/m_data.gd", "class_name MData\nextends RefCounted\n")
        self.write("master_data/domain/m_dom.gd", "class_name MDom\nextends RefCounted\n")
        self.write("core/data/c_data.gd", "class_name CData\nextends RefCounted\n")
        self.write("core/domain/c_dom.gd", "class_name CDom\nextends RefCounted\n")

    def test_d1_domain_refs_data(self):
        """前提: domain が data の class_name（AApiRepository）を型に使う。
        期待: D1。識別子による参照も検出できること。"""
        self.write("contexts/a/domain/x.gd", "extends RefCounted\nvar r: AApiRepository\n")
        self.assert_rules(["D1"])

    def test_d1_domain_refs_presentation_by_path(self):
        """前提: domain が presentation のスクリプトを preload する。
        期待: D1。パス（preload）による参照も検出できること。"""
        self.write("contexts/a/domain/x.gd",
                   'extends RefCounted\nconst P = preload("res://contexts/a/presentation/p/p_presenter.gd")\n')
        self.assert_rules(["D1"])

    def test_d2_extends_node(self):
        """前提: domain が Node を直接継承する。 期待: D2。"""
        self.write("contexts/a/domain/x.gd", "extends Node\n")
        self.assert_rules(["D2"])

    def test_d2_extends_chain_via_class(self):
        """前提: domain が、Node2D を継承する自作クラス（BaseNode）を継承する。
        期待: D2。直接でなく継承の連鎖の先で Node 系になるものを見逃さない。"""
        self.write("core/domain/base_node.gd", "class_name BaseNode\nextends Node2D\n")
        self.write("contexts/a/domain/x.gd", "extends BaseNode\n")
        self.assert_rules(["D2"])

    def test_d2_engine_identifiers_and_get_tree(self):
        """前提: master_data/domain が HTTPRequest を使い、get_tree() も呼ぶ。
        期待: D2 が 2 件（型の使用と get_tree() を別々に報告する）。"""
        self.write("master_data/domain/x.gd", "extends RefCounted\nvar h := HTTPRequest.new()\nfunc f():\n\tget_tree()\n")
        report = cd.run_check(self.root)
        self.assertEqual(["D2", "D2"], [v.rule for v in report.violations])

    def test_d2_tscn(self):
        """前提: domain が .tscn を preload する。
        期待: D2。Node を継承しなくても、シーンへの依存はエンジン依存になる。"""
        self.write("core/domain/x.gd", 'extends RefCounted\nconst S = preload("res://core/presentation/t.tscn")\n')
        self.assertIn("D2", self.rules())

    def test_p1_presentation_refs_data(self):
        """前提: 同じコンテキストの presentation が data の型（Repository の付かない名前）を参照する。
        期待: P1 だけ（P3 は Repository の型名の規則で別。重なりはここで固定しない）。"""
        self.write("contexts/a/data/a_api.gd", "class_name AApi\nextends RefCounted\n")
        self.write("contexts/a/presentation/p/q_presenter.gd",
                   "class_name QPresenter\nextends Control\nvar r: AApi\n")
        self.assert_rules(["P1"])

    def test_p1_presentation_refs_core_data(self):
        """前提: presentation が core/data を参照する。
        期待: P1。同じコンテキスト内に限らず、data 層全般が対象であること。"""
        self.write("contexts/a/presentation/p/q_presenter.gd", "class_name QPresenter\nextends Control\nvar r: CData\n")
        self.assert_rules(["P1"])

    def test_p2_and_x1_presentation_other_context_entity(self):
        """前提: presentation が他コンテキストの entity（use_cases 以外）を参照する。
        期待: P2 と X1 の両方（presentation 側の規則とコンテキスト間の規則を両方破っている）。"""
        self.write("contexts/a/presentation/p/q_presenter.gd",
                   "class_name QPresenter\nextends Control\nvar r: BEntity\n")
        self.assert_rules(["P2", "X1"])

    def test_presentation_other_context_use_case_ok(self):
        """前提: presentation が他コンテキストの UseCase、master_data/domain、core/domain を参照する。
        期待: 違反なし。許可される参照の境界（use_cases は可）を固定する。"""
        self.write("contexts/a/presentation/p/q_presenter.gd",
                   "class_name QPresenter\nextends Control\nvar r: BUseCase\nvar m: MDom\nvar c: CDom\n")
        self.assert_rules([])

    def test_da1_data_refs_presentation(self):
        """前提: data が presentation の class_name を参照する。 期待: Da1。"""
        self.write("contexts/a/data/x.gd", "extends RefCounted\nvar r: PPresenter\n")
        self.assert_rules(["Da1"])

    def test_da1_data_refs_other_context_use_case(self):
        """前提: data が他コンテキストの UseCase を参照する。
        期待: Da1 だけ。UseCase は X1 では許可だが、data からは参照してはならない。"""
        self.write("contexts/a/data/x.gd", "extends RefCounted\nvar r: BUseCase\n")
        self.assert_rules(["Da1"])

    def test_data_allowed_refs(self):
        """前提: data が core/data・core/domain・master_data/domain を参照する。 期待: 違反なし。"""
        self.write("contexts/a/data/x.gd", "extends RefCounted\nvar a: CData\nvar b: CDom\nvar c: MDom\n")
        self.assert_rules([])

    def test_x1_domain_refs_other_context_entity(self):
        """前提: domain が他コンテキストの entity を参照する。 期待: X1（presentation でないので P2 は出ない）。"""
        self.write("contexts/a/domain/x.gd", "extends RefCounted\nvar r: BEntity\n")
        self.assert_rules(["X1"])

    def test_domain_refs_other_context_use_case_ok(self):
        """前提: domain が他コンテキストの UseCase を参照する。 期待: 違反なし。"""
        self.write("contexts/a/domain/x.gd", "extends RefCounted\nvar r: BUseCase\n")
        self.assert_rules([])

    def test_m1_context_refs_master_data(self):
        """前提: contexts の data が master_data/data を参照する。
        期待: M1（master_data は domain だけ参照できる）。"""
        self.write("contexts/a/data/x.gd", "extends RefCounted\nvar r: MData\n")
        self.assert_rules(["M1"])

    def test_m2_master_refs_context(self):
        """前提: master_data が他コンテキストの UseCase を参照する。 期待: M2。"""
        self.write("master_data/domain/x.gd", "extends RefCounted\nvar r: BUseCase\n")
        self.assert_rules(["M2"])

    def test_m2_master_refs_app(self):
        """前提: master_data が app のスクリプトを preload する。
        期待: A1（app 参照は種別を問わず禁止なので、M2 でなく A1 で報告される）。"""
        self.write("master_data/data/x.gd", 'extends RefCounted\nconst A = preload("res://app/app_context.gd")\n')
        self.assert_rules(["A1"])

    def test_master_data_allowed_refs(self):
        """前提: master_data が自分の domain と core を参照する。 期待: 違反なし。"""
        self.write("master_data/data/x.gd", "extends RefCounted\nvar a: MDom\nvar b: CData\nvar c: CDom\n")
        self.assert_rules([])

    def test_c1_core_refs_context_and_master(self):
        """前提: core が contexts と master_data を参照する。 期待: C1 が 2 件。"""
        self.write("core/data/x.gd", "extends RefCounted\nvar a: BUseCase\nvar b: MDom\n")
        report = cd.run_check(self.root)
        self.assertEqual(["C1", "C1"], [v.rule for v in report.violations])

    def test_a1_app_path_from_context(self):
        """前提: contexts の domain が app のスクリプトを preload する。 期待: A1。"""
        self.write("contexts/a/domain/x.gd",
                   'extends RefCounted\nconst A = preload("res://app/app_context.gd")\n')
        self.assert_rules(["A1"])

    def test_a1_autoload_name_from_domain_and_data(self):
        """前提: contexts の domain・data、core の data がオートロード名を使う。
        期待: A1 が 3 件。オートロード名は presentation だけの特権であること。"""
        self.write("contexts/a/domain/x.gd", "extends RefCounted\nvar a := AppContext\n")
        self.write("contexts/a/data/y.gd", "extends RefCounted\nvar a := Toast\n")
        self.write("core/data/z.gd", "extends RefCounted\nvar a := EventBus\n")
        report = cd.run_check(self.root)
        self.assertEqual(["A1", "A1", "A1"], [v.rule for v in report.violations])

    def test_autoload_name_from_presentation_ok(self):
        """前提: contexts と core の presentation がオートロード名を使う。 期待: 違反なし。"""
        self.write("contexts/a/presentation/p/q_presenter.gd",
                   "class_name QPresenter\nextends Control\nvar a := AppContext\nvar b := SceneRouter\n")
        self.write("core/presentation/t.gd", "extends Node\nvar a := EventBus\n")
        self.assert_rules([])

    def test_l1_autoload_with_class_name(self):
        """前提: オートロードに登録したスクリプトが class_name を宣言する。
        期待: L1（Godot の "Class hides an autoload singleton" を事前に防ぐ）。"""
        self.project('SceneRouter="*res://app/scene_router.gd"\n')
        self.write("app/scene_router.gd", "class_name SceneRouter\nextends Node\n")
        self.assert_rules(["L1"])

    def test_n1_placement(self):
        """前提: 接尾辞（_use_case / _presenter / _api_repository / local_*_repository / _response）の
        ファイルを、置いてはならない場所に 5 つ置く。
        期待: N1 が 5 件（接尾辞ごとに検出できる。1 つ漏れても件数でわかる）。"""
        self.write("contexts/a/data/x_use_case.gd", "extends RefCounted\n")
        self.write("contexts/a/domain/y_presenter.gd", "extends RefCounted\n")
        self.write("contexts/a/domain/z_api_repository.gd", "extends RefCounted\n")
        self.write("contexts/a/domain/local_w_repository.gd", "extends RefCounted\n")
        self.write("contexts/a/domain/v_response.gd", "extends RefCounted\n")
        report = cd.run_check(self.root)
        self.assertEqual(["N1"] * 5, [v.rule for v in report.violations])

    def test_n1_shared_use_case_in_core_moon_ok(self):
        """前提: *_use_case.gd を core/domain/moon/ に置く（共有の表示専用 UseCase の例外）。
        期待: 違反なし。"""
        self.write("core/domain/moon/g_use_case.gd", "class_name GUseCase\nextends RefCounted\n")
        self.assert_rules([])

    def test_n1_use_case_in_other_core_dir_ng(self):
        """前提: *_use_case.gd を core/domain/ 直下に置く。 期待: N1（例外は moon/ だけ）。"""
        self.write("core/domain/g_use_case.gd", "class_name GUseCase\nextends RefCounted\n")
        self.assert_rules(["N1"])

    def test_n1_placement_ok(self):
        """前提: local_*_repository と _response を正しい場所（data/repositories・data/api）に置く。
        期待: 違反なし。"""
        self.write("contexts/a/data/repositories/local_t_repository.gd", "class_name LocalTRepository\nextends RefCounted\n")
        self.write("contexts/a/data/api/v_response.gd", "class_name VResponse\nextends RefCounted\n")
        self.assert_rules([])

    def test_n1_class_name_mismatch(self):
        """前提: ファイル名 foo_bar.gd に class_name FooBaz。 期待: N1（パスカルケースと不一致）。"""
        self.write("contexts/a/domain/entities/foo_bar.gd", "class_name FooBaz\nextends RefCounted\n")
        self.assert_rules(["N1"])

    def test_n1_http_repository_placement(self):
        """前提: *_http_repository.gd（HTTP で本文を取る実装）を domain に置く。 期待: N1（data/repositories/ にだけ置ける）。
        正しい場所（data/repositories/）に置いたものは違反にならない。"""
        self.write("contexts/a/domain/x_http_repository.gd", "extends RefCounted\n")
        self.assert_rules(["N1"])
        os.remove(os.path.join(self.root, "contexts/a/domain/x_http_repository.gd"))
        self.write("contexts/a/data/repositories/x_http_repository.gd", "class_name XHttpRepository\nextends RefCounted\n")
        self.assert_rules([])

    def _contract(self, name="foo"):
        """R1 のテスト用に契約（domain/repositories/<name>_repository.gd）を書く。"""
        self.write("contexts/a/domain/repositories/%s_repository.gd" % name,
                   "class_name %sRepository\nextends RefCounted\n" % cd.pascal(name))

    def test_r1_impl_names_derived_from_contract_ok(self):
        """前提: 契約 FooRepository に対し、local_foo_repository・foo_api_repository・foo_http_repository の 3 実装。
        期待: 違反なし（R1 が許す 3 つの形）。"""
        self._contract("foo")
        for stem in ("local_foo_repository", "foo_api_repository", "foo_http_repository"):
            self.write("contexts/a/data/repositories/%s.gd" % stem,
                       "class_name %s\nextends FooRepository\n" % cd.pascal(stem))
        self.assert_rules([])

    def test_r1_impl_name_not_derived_from_contract(self):
        """前提: 契約 FooRepository の実装が local_bar_repository.gd（契約名から導けない）。
        期待: R1。"""
        self._contract("foo")
        self.write("contexts/a/data/repositories/local_bar_repository.gd",
                   "class_name LocalBarRepository\nextends FooRepository\n")
        self.assert_rules(["R1"])

    def test_r1_old_notification_name_ng(self):
        """前提: 契約 NotificationRepository の実装が notification_api_http_repository.gd（改名前の名前）。
        期待: R1（_api_ と _http_ の混在は許さない）。"""
        self._contract("notification")
        self.write("contexts/a/data/repositories/notification_api_http_repository.gd",
                   "class_name NotificationApiHttpRepository\nextends NotificationRepository\n")
        self.assert_rules(["R1"])

    def test_r1_ignores_non_repository_extends(self):
        """前提: data/repositories/ の local_*_repository が RefCounted を継承する（契約がない）。
        期待: 違反なし（R1 は Repository 契約を継承するものだけを見る）。"""
        self.write("contexts/a/data/repositories/local_t_repository.gd",
                   "class_name LocalTRepository\nextends RefCounted\n")
        self.assert_rules([])

    def test_n2_mst_prefix_only_for_tables(self):
        """前提: master_data/domain/entities/ に、テーブル名の mst_item.gd と、テーブルでない mst_lookup_status.gd。
        期待: N2 は mst_lookup_status.gd だけ（1 件）。"""
        self.write("master_data/domain/entities/mst_item.gd", "class_name MstItem\nextends RefCounted\n")
        self.write("master_data/domain/entities/mst_lookup_status.gd", "class_name MstLookupStatus\nextends RefCounted\n")
        report = cd.run_check(self.root)
        self.assertEqual([("master_data/domain/entities/mst_lookup_status.gd", "N2")],
                         [(v.path, v.rule) for v in report.violations])

    def test_n2_repository_contracts_and_other_dirs_excluded(self):
        """前提: mst_*_repository.gd（契約。テーブル一覧に無い名前でも可）と、master_data の外の mst_x.gd。
        期待: 違反なし（N2 の対象は master_data/ の mst_*.gd から契約を除いたもの）。"""
        self.write("master_data/domain/repositories/mst_foo_repository.gd",
                   "class_name MstFooRepository\nextends RefCounted\n")
        self.write("contexts/a/domain/entities/mst_x.gd", "class_name MstX\nextends RefCounted\n")
        self.assert_rules([])

    def test_n2_mst_tables_has_fifteen_entries(self):
        """期待: MST_TABLES は 15 件で、ログインボーナスの content 2 つとガチャの 5 表を含む（設計 4 節・gacha 3-2）。"""
        self.assertEqual(15, len(cd.MST_TABLES))
        for table in ("mst_gacha_cost", "mst_gacha_rarity_rate", "mst_gacha_step",
                      "mst_gacha_step_bonus", "mst_gacha_step_bonus_content"):
            self.assertIn(table, cd.MST_TABLES)
        self.assertIn("mst_login_bonus_content", cd.MST_TABLES)
        self.assertIn("mst_vip_login_bonus_content", cd.MST_TABLES)

    def test_r1_n2_cannot_use_pending(self):
        """前提: 許可リストに R1・N2 の行を書く。 期待: PL1（許可リストを使えるのは P3〜F1 だけ）。"""
        for rule in ("R1", "N2"):
            self.write("tools/dependency_pending.txt", "%s\tx.gd\t1\t理由\n" % rule)
            self.assertIn("PL1", sorted(set(v.rule for v in cd.run_check(self.root).violations)))

    def test_y1_preload_cycle(self):
        """前提: m1.gd と m2.gd が互いを preload する。
        期待: Y1。Godot が解決できない循環を事前に見つける。"""
        self.write("core/domain/m1.gd", 'extends RefCounted\nconst O = preload("res://core/domain/m2.gd")\n')
        self.write("core/domain/m2.gd", 'extends RefCounted\nconst O = preload("res://core/domain/m1.gd")\n')
        self.assert_rules(["Y1"])

    def test_s1_outside_layer(self):
        """前提: core 直下（層ディレクトリの外）にファイルを置く。 期待: S1。"""
        self.write("core/loose.gd", "extends RefCounted\n")
        self.assert_rules(["S1"])

    def test_ref_to_class_outside_check_dirs_is_ignored(self):
        """前提: 新構成の core が、検査対象外のディレクトリ（other/）の class_name を参照する。
        期待: 違反なし。参照先の層が決まらないので読み飛ばす（旧構成のルール O1 は廃止した）。"""
        self.write("other/old.gd", "class_name OtherThing\nextends RefCounted\n")
        self.write("core/domain/x.gd", "extends RefCounted\nvar a: OtherThing\n")
        self.assert_rules([])

    def test_t1_production_refs_tests(self):
        """前提: 本番コード（core）が tests/ のクラスを参照する。 期待: T1。"""
        self.write("tests/helper.gd", "class_name Helper\nextends RefCounted\n")
        self.write("core/domain/x.gd", "extends RefCounted\nvar a: Helper\n")
        self.assert_rules(["T1"])

    # --- qa/（error-report-to-slack 設計 3-4） ---
    def test_t1_production_refs_qa_by_path_and_class_name(self):
        """前提: 本番コード（core・contexts）が qa/ のスクリプトをパスと class_name で参照する。
        期待: T1 が 2 件。classify が qa を未知として落とすと、製品に qa/ への依存が残っても検出されない穴を守る。"""
        self.write("qa/error_report/report_limits.gd", "class_name ReportLimits\nextends RefCounted\n")
        self.write("core/domain/x.gd",
                   'extends RefCounted\nconst A = preload("res://qa/error_report/report_limits.gd")\n')
        self.write("contexts/a/domain/y.gd", "extends RefCounted\nvar a: ReportLimits\n")
        report = cd.run_check(self.root)
        self.assertEqual([("T1", "contexts/a/domain/y.gd"), ("T1", "core/domain/x.gd")],
                         sorted((v.rule, v.path) for v in report.violations))

    def test_t1_presentation_refs_qa_autoload_by_name(self):
        """前提: qa/ のスクリプトが autoload（QaErrorReporter）で、core/presentation がそれを名前で参照する。
        期待: T1。presentation はオートロード名の参照が A1 で許されるので、参照先を見ないと素通りする（回帰）。"""
        self.project('QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"\n')
        self.write("qa/error_report/qa_error_reporter.gd", "extends Node\n")
        self.write("core/presentation/e.gd", "extends Control\nfunc f():\n\tQaErrorReporter.go()\n")
        self.assert_rules(["T1"])

    def test_t1_autoload_name_from_non_presentation_is_t1_only(self):
        """前提: domain が qa/ の autoload を名前で参照する。 期待: T1 だけ（参照先の種別を先に見て、A1 と二重に出さない）。"""
        self.project('QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"\n')
        self.write("qa/error_report/qa_error_reporter.gd", "extends Node\n")
        self.write("contexts/a/domain/x.gd", "extends RefCounted\nvar a := QaErrorReporter\n")
        self.assert_rules(["T1"])

    def test_qa_may_use_autoload_names_and_not_checked_as_source(self):
        """前提: qa/ が AppContext・EventBus を名前で参照し、contexts の class_name も参照する。
        期待: 違反なし。qa/ は debug/・tests/ と同じく参照元としては検査しない（設計 3-4。M1 の例外を含む）。"""
        self.write("contexts/a/domain/z.gd", "class_name Z\nextends RefCounted\n")
        self.write("qa/error_report/a.gd", "class_name A\nextends RefCounted\nvar t := AppContext\nvar e := EventBus\nvar z: Z\n")
        self.assert_rules([])

    def test_qa_is_checked_and_counted(self):
        """前提: qa/ に 1 ファイル。 期待: 検査対象に数える（検査対象外に数えない）。"""
        self.project()
        self.write("qa/error_report/a.gd", "class_name A\nextends RefCounted\n")
        report = cd.run_check(self.root)
        self.assertEqual(0, report.skipped)
        self.assertGreaterEqual(report.checked, 1)

    def test_n1_applies_to_qa(self):
        """前提: qa/ の class_name がファイル名のパスカルケースでない。 期待: N1（qa/ にも命名規則が効く）。"""
        self.write("qa/error_report/report_limits.gd", "class_name Limits\nextends RefCounted\n")
        self.assert_rules(["N1"])

    def test_v1_v2_f1_apply_to_qa(self):
        """前提: qa/ に static var・型なし var・501 行のファイル。 期待: V1・V2・F1（設計 3-4 の仮置き: 効かせる）。
        層の規則（P3 など）は qa/ に出ない。"""
        self.write("qa/error_report/a.gd", "class_name A\nextends RefCounted\nstatic var n: int = 0\nvar x = 1\n")
        self.write("qa/error_report/big.gd", "class_name Big\nextends RefCounted\n" + "var a: int = 0\n" * 499)
        report = cd.run_check(self.root)
        self.assertEqual(["F1", "V1", "V2"], sorted(v.rule for v in report.violations))


PENDING_PATH = "tools/dependency_pending.txt"
HEADER = "# コメント\n\n"

# 規則ごとの「違反が 1 行ある最小のファイル」: (規則 ID, パス, 違反の行, 違反のない行)
SAMPLES = {
    "P3": ("contexts/a/presentation/x/x_presenter.gd", "var _r: AuthRepository\n", "var _r: AuthUseCase\n"),
    "U1": ("contexts/a/domain/use_cases/x_use_case.gd", "func f(d: Dictionary) -> void:\n\tpass\n",
           "func f(d: String) -> void:\n\tpass\n"),
    "U2": ("contexts/a/domain/entities/x_result.gd", "var d: Dictionary\n", "var d: String\n"),
    "H1": ("core/presentation/x.gd", "var h: HTTPRequest\n", "var h: Node\n"),
    "V1": ("core/presentation/x.gd", "static var count: int = 0\n", "var count: int = 0\n"),
    "V2": ("core/presentation/x.gd", "var x = 1\n", "var x := 1\n"),
    "J1": ("contexts/a/presentation/x/x_text.gd", 'const A := "日本語"\n', 'const A := "English"\n'),
}


class Pending(Case):
    """許可リスト方式の規則（3-1・3-2）。行単位の検出と、許可リストの 3 つの約束を守る。"""

    def pending(self, *rows):
        """許可リストを書く。rows は (規則ID, パス, 件数, 理由) のタプル。"""
        self.write(PENDING_PATH, HEADER + "".join("\t".join(str(c) for c in r) + "\n" for r in rows))

    def check(self):
        return cd.run_check(self.root)

    def rules_of(self, report):
        return sorted(set(v.rule for v in report.violations))

    # --- 各規則: 検出・一致・多い・少ない（表で回す） ---
    def test_each_rule_detected_without_pending(self):
        """前提: 規則ごとの最小の違反ファイル（許可リストなし）。 期待: その規則だけが出る。"""
        for rule, (path, bad, _ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, bad)
                self.assertEqual([rule], self.rules_of(self.check()))
                os.remove(os.path.join(self.root, path))

    def test_each_rule_passes_when_clean(self):
        """前提: 違反のない行だけのファイル。 期待: 違反なし（誤検知しない）。"""
        for rule, (path, _bad, ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, ok)
                self.assertEqual([], self.check().violations)
                os.remove(os.path.join(self.root, path))

    def test_each_rule_passes_when_count_matches(self):
        """前提: 違反 1 行を許可リストに 1 件で載せる。 期待: 通り、許容件数に数えられる。"""
        for rule, (path, bad, _ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, bad)
                self.pending((rule, path, 1, "テスト"))
                report = self.check()
                self.assertEqual([], report.violations)
                self.assertEqual({rule: 1}, report.allowed)
                os.remove(os.path.join(self.root, path))

    def test_each_rule_fails_when_more_than_allowed(self):
        """前提: 違反 2 行、許可リストは 1 件。 期待: その規則が失敗（件数を超えた分は新しい違反）。"""
        for rule, (path, bad, _ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, bad + bad)
                self.pending((rule, path, 1, "テスト"))
                self.assertEqual([rule], self.rules_of(self.check()))
                os.remove(os.path.join(self.root, path))

    def test_each_rule_fails_when_fewer_than_allowed(self):
        """前提: 違反 1 行、許可リストは 2 件。 期待: その規則が失敗（件数を減らす・縮める）。"""
        for rule, (path, bad, _ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, bad)
                self.pending((rule, path, 2, "テスト"))
                report = self.check()
                self.assertEqual([rule], self.rules_of(report))
                self.assertEqual(PENDING_PATH, report.violations[0].path)
                os.remove(os.path.join(self.root, path))

    def test_each_rule_fails_when_resolved_but_still_listed(self):
        """前提: 違反が 0 になったのに許可リストに行が残っている。 期待: 失敗（行の削除を促す）。"""
        for rule, (path, _bad, ok) in SAMPLES.items():
            with self.subTest(rule=rule):
                self.write(path, ok)
                self.pending((rule, path, 1, "テスト"))
                report = self.check()
                self.assertEqual([rule], self.rules_of(report))
                self.assertIn("削除", report.violations[0].message)
                os.remove(os.path.join(self.root, path))

    def test_pending_is_per_file(self):
        """前提: 許可リストにあるのは別のファイル。 期待: 違反ファイルは許されず失敗。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        self.write("core/presentation/y.gd", "var h: HTTPRequest\n")
        self.pending(("H1", "core/presentation/x.gd", 1, "テスト"))
        report = self.check()
        self.assertEqual([("core/presentation/y.gd", "H1")], [(v.path, v.rule) for v in report.violations])

    # --- コメント・文字列・複数行（誤検知しない / 取りこぼさない） ---
    def test_comment_and_string_do_not_trigger(self):
        """前提: コメントと文字列（1 行・三連引用符）の中にだけ、各規則の語を書く。 期待: 違反なし。"""
        self.write("contexts/a/presentation/x/x_presenter.gd",
                   '# AuthRepository を持たない。HTTPRequest も使わない\n'
                   'var a := "AuthRepository HTTPRequest static var x = 1"\n'
                   'var b := """\nvar_c: LoginBonusStateRepository\nHTTPRequest\n"""\n')
        self.write("contexts/a/domain/use_cases/x_use_case.gd",
                   '# Dictionary と Array を返さない\nvar a := "Dictionary Array"\n')
        self.write("contexts/a/domain/entities/x_result.gd", 'var a := "Dictionary"  # Dictionary\n')
        self.write("core/presentation/x.gd", '# static var x = 1\n# var y = 2\nvar a := "var z = 3"\n')
        self.assertEqual([], self.check().violations)

    def test_multiline_argument_list_is_detected(self):
        """前提: U1 の Dictionary が、複数行に分かれた引数リストの途中の行にある。 期待: U1（行単位で拾える）。"""
        self.write("contexts/a/domain/use_cases/x_use_case.gd",
                   "func handle(\n\t\tid: String,\n\t\tdata: Dictionary,\n\t) -> void:\n\tpass\n")
        report = self.check()
        self.assertEqual([("U1", 3)], [(v.rule, v.line) for v in report.violations])

    # --- P3 ---
    def test_p3_variants(self):
        """P3: 型・変数名（接頭辞なし含む）・AppContext の取得メソッドを拾う。1 行 1 件。 UseCase 名は拾わない。"""
        self.write("contexts/a/presentation/x/x_presenter.gd",
                   "var _repository: FooRepository\n"      # 1 行に 2 つあっても 1 件
                   "var p := _repository.calendars()\n"
                   "var q := AppContext.foo_repository()\n"
                   "var u := AppContext.foo_use_case()\n"
                   "var w: RepositoryHelperUseCase\n")
        report = self.check()
        self.assertEqual([("P3", 1), ("P3", 2), ("P3", 3)], [(v.rule, v.line) for v in report.violations])

    def test_p3_only_presentation(self):
        """P3: presentation の外（data・domain）の Repository は対象外。"""
        self.write("contexts/a/domain/use_cases/x_use_case.gd", "var _r: AuthRepository\n")
        self.write("contexts/a/data/repositories/local_x_repository.gd", "var _r: AuthRepository\n")
        self.assertEqual([], self.check().violations)

    # --- U1 ---
    def test_u1_array_rules(self):
        """U1: 型なし Array は違反。Array[...]・PackedStringArray は可。Dictionary は違反。"""
        self.write("contexts/a/domain/use_cases/x_use_case.gd",
                   "var a: Array\nvar b: Array[String]\nvar c: PackedStringArray\nvar d: Array[Dictionary]\n"
                   "var e := {}\nvar f: Array = []\n")
        report = self.check()
        self.assertEqual([("U1", 1), ("U1", 4), ("U1", 6)], [(v.rule, v.line) for v in report.violations])

    def test_u1_only_use_cases(self):
        """U1: use_cases の外（entities）の Dictionary は対象外。"""
        self.write("contexts/a/domain/entities/x.gd", "var a: Dictionary\n")
        self.assertEqual([], self.check().violations)

    # --- U2 ---
    def test_u2_targets(self):
        """U2: domain の *_result.gd と domain/repositories/ の契約が対象。data の *_result.gd と entities は対象外。"""
        self.write("contexts/a/domain/repositories/x_repository.gd", "func f() -> Dictionary:\n\treturn {}\n")
        self.write("contexts/a/data/api/y_result.gd", "var a: Dictionary\n")
        self.write("contexts/a/domain/entities/z.gd", "var a: Dictionary\n")
        report = self.check()
        self.assertEqual([("contexts/a/domain/repositories/x_repository.gd", "U2")],
                         [(v.path, v.rule) for v in report.violations])

    # --- H1 ---
    def test_h1_names(self):
        """H1: HTTPRequest・WebSocketPeer・FileAccess・DirAccess を拾う。別の語の一部（MyHTTPRequest）は拾わない。"""
        self.write("contexts/a/presentation/x/x_presenter.gd",
                   "var a: HTTPRequest\nvar b := WebSocketPeer.new()\nvar c := FileAccess.open()\n"
                   "var d := DirAccess.open()\nvar e: MyHTTPRequest\n")
        report = self.check()
        self.assertEqual([1, 2, 3, 4], [v.line for v in report.violations])

    def test_h1_only_presentation(self):
        """H1: data 層の HTTPRequest は対象外（presentation の規則）。"""
        self.write("contexts/a/data/api/x.gd", "var a: HTTPRequest\n")
        self.assertEqual([], self.check().violations)

    # --- V1 ---
    def test_v1_regex_cache_allowed(self):
        """V1: `static var _名前: RegEx`（型つき・:= の両方）は許可。名前が _ で始まらない・型が違うものは違反。"""
        self.write("core/presentation/x.gd",
                   "static var _a: RegEx = null\n"
                   "static var _b := RegEx.new()\n"
                   "static var c: RegEx = null\n"
                   "static var _d: int = 0\n"
                   "static var tick := 1.0\n")
        report = self.check()
        self.assertEqual([3, 4, 5], [v.line for v in report.violations])

    # --- V2 ---
    def test_v2_forms(self):
        """V2: `var x = 1`・初期値なしの `var x`・注釈つき・static つきは違反。型つきは通る。"""
        self.write("core/presentation/x.gd",
                   "var a = 1\n"
                   "var b\n"
                   "@onready var c = $Node\n"
                   "static var _d = null\n"
                   "var e: int = 1\n"
                   "var f := 1\n"
                   "@onready var g: Label = $Label\n"
                   "\tvar h = 2\n"
                   "for i in range(3):\n\tpass\n"
                   "var j: Callable = func(k): return k\n")
        report = self.check()
        self.assertEqual([("V2", 1), ("V2", 2), ("V2", 3), ("V2", 4), ("V2", 8)],
                         sorted((v.rule, v.line) for v in report.violations if v.rule == "V2"))

    def test_v2_not_in_tests_or_debug(self):
        """V2: tests/・debug/ は対象外（本番コードだけ）。"""
        self.write("tests/unit/x_test.gd", "var a = 1\n")
        self.write("debug/x.gd", "var a = 1\n")
        self.assertEqual([], self.check().violations)

    # --- F1 ---
    def big(self, path, lines):
        self.write(path, "var a: int = 0\n" * lines)

    def test_f1_detect_and_targets(self):
        """F1: presenter・app/・core/presentation/ の 500 行超が対象。500 行ちょうど・他の場所は対象外。"""
        self.big("contexts/a/presentation/x/x_presenter.gd", 501)
        self.big("app/app_context.gd", 501)
        self.big("core/presentation/big.gd", 501)
        self.big("contexts/a/presentation/x/ok_presenter.gd", 500)
        self.big("contexts/a/domain/entities/big.gd", 900)
        report = self.check()
        self.assertEqual(["F1"] * 3, [v.rule for v in report.violations])
        self.assertEqual(["app/app_context.gd", "contexts/a/presentation/x/x_presenter.gd", "core/presentation/big.gd"],
                         [v.path for v in report.violations])

    def test_f1_extra_files(self):
        """F1: F1_EXTRA_FILES（reverb_client.gd と api_client.gd）も対象。500 行ちょうどは通り、501 行は失敗。同じ場所の他のファイルは対象外。"""
        for path, other in (
            ("contexts/notification/data/realtime/reverb_client.gd", "contexts/notification/data/realtime/other.gd"),
            ("core/data/http/api_client.gd", "core/data/http/other.gd"),
        ):
            with self.subTest(path=path):
                self.big(path, 500)
                self.big(other, 900)
                self.assertEqual([], self.check().violations)
                self.big(path, 501)
                report = self.check()
                self.assertEqual([("F1", path)], [(v.rule, v.path) for v in report.violations])
                self.big(path, 500)

    def test_f1_limit_is_fixed_at_500(self):
        self.assertEqual(
            500, cd.F1_LIMIT,
            "F1 の上限は 500 で固定。緩めない（人の決定 2026-12-15）。変えるときは人の決定と設計の修正が先",
        )

    def test_f1_same_lines_pass(self):
        """F1: 許可リストの行数と同じなら通る。"""
        self.big("app/app_context.gd", 550)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        report = self.check()
        self.assertEqual([], report.violations)
        self.assertEqual({"F1": 1}, report.allowed)

    def test_f1_increase_fails(self):
        """F1: 行数が許可リストより増えたら失敗。"""
        self.big("app/app_context.gd", 551)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        self.assertEqual(["F1"], self.rules_of(self.check()))

    def test_f1_decrease_fails(self):
        """F1: 500 行を超えたまま減っても失敗（件数を実際の行数に直す）。"""
        self.big("app/app_context.gd", 549)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        report = self.check()
        self.assertEqual([("F1", "app/app_context.gd")], [(v.rule, v.path) for v in report.violations])
        self.assertIn("550 行から 549 行に減った", report.violations[0].message)
        self.assertEqual({}, report.allowed)

    def test_f1_at_limit_fails_until_removed(self):
        """F1: 500 行以下になったのに行が残っていたら失敗（削除を促す）。"""
        self.big("app/app_context.gd", 500)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        report = self.check()
        self.assertEqual([("F1", PENDING_PATH)], [(v.rule, v.path) for v in report.violations])

    def test_f1_missing_file_fails(self):
        """F1: 許可リストのファイルが無くなったら失敗（行の削除を促す）。"""
        self.pending(("F1", "app/gone.gd", 550, "テスト"))
        self.assertEqual(["F1"], self.rules_of(self.check()))

    def test_f1_comment_lines_count(self):
        """F1: 行数はコメント・空行も含む（ファイルの行数）。"""
        self.write("app/app_context.gd", "# c\n" * 501)
        self.assertEqual(["F1"], self.rules_of(self.check()))

    # --- 許可リストの読み込み ---
    def test_loader_skips_comments_and_blank_lines(self):
        """読み込み: # 始まりと空行は無視する。理由にタブが含まれてもよい。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        self.write(PENDING_PATH, "# c\n\n   \n# d\nH1\tcore/presentation/x.gd\t1\t理由\tにタブ\n")
        self.assertEqual([], self.check().violations)

    def test_loader_rejects_bad_rows(self):
        """読み込み: 列が足りない・件数が整数でない・0・理由が空・未知の規則・既存の規則・重複は PL1 で失敗。"""
        rows = [
            "H1\tcore/presentation/x.gd\t1",             # 列が足りない
            "H1\tcore/presentation/x.gd\tabc\t理由",    # 件数が整数でない
            "H1\tcore/presentation/x.gd\t0\t理由",      # 0
            "H1\tcore/presentation/x.gd\t1\t",          # 理由が空
            "ZZ\tcore/presentation/x.gd\t1\t理由",      # 未知の規則
            "D1\tcore/presentation/x.gd\t1\t理由",      # 既存の規則には使えない
        ]
        for row in rows:
            with self.subTest(row=row):
                self.write(PENDING_PATH, row + "\n")
                report = self.check()
                self.assertEqual(["PL1"], self.rules_of(report))
                self.assertEqual(PENDING_PATH, report.violations[0].path)
                self.assertEqual(1, report.violations[0].line)

    def test_loader_rejects_duplicate(self):
        """読み込み: 同じ規則・パスの重複は PL1。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        self.pending(("H1", "core/presentation/x.gd", 1, "a"), ("H1", "core/presentation/x.gd", 1, "b"))
        self.assertEqual(["PL1"], self.rules_of(self.check()))

    def test_missing_pending_file_means_no_allowance(self):
        """許可リストが無ければ棚上げなし（違反はそのまま出る）。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        self.assertEqual(["H1"], self.rules_of(self.check()))

    def test_permanent_row_is_shrink_checked_too(self):
        """恒久の行（理由が「恒久:」）も縮みの判定は同じ。違反が減れば失敗。"""
        self.write("contexts/a/domain/repositories/x_repository.gd", "var a: String\n")
        self.pending(("U2", "contexts/a/domain/repositories/x_repository.gd", 1, "恒久: 対応表"))
        self.assertEqual(["U2"], self.rules_of(self.check()))

    def test_existing_rules_ignore_pending(self):
        """既存の規則（A1 など）の違反は、許可リストに別の規則の行を書いても消えない（違反ゼロを保つ）。"""
        self.write("core/domain/x.gd", "extends RefCounted\nvar a: Toast\n")
        self.pending(("P3", "core/domain/x.gd", 1, "無関係の行"))
        report = self.check()
        self.assertIn("A1", self.rules_of(report))
        # A1 の違反は 1 件のまま（許可リストの行は P3 の縮みの失敗を別に出すだけ）
        self.assertEqual(1, len([v for v in report.violations if v.rule == "A1"]))

    def test_f1_missing_file_message_says_no_file(self):
        """F1: 対象ファイルが消えたときは「ファイルが無い」旨の文言（500 行以下になった、とは別）。"""
        self.pending(("F1", "app/gone.gd", 550, "テスト"))
        msg = self.check().violations[0].message
        self.assertIn("ファイルが無い", msg)
        self.assertNotIn("行以下", msg)

    def test_f1_shrunk_to_limit_message_says_below_limit(self):
        """F1: 減って 500 行以下になったときは「行以下」の文言で、「減った」とは言わない。"""
        self.big("app/app_context.gd", 500)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        msg = self.check().violations[0].message
        self.assertIn("行以下", msg)
        self.assertNotIn("減った", msg)

    def test_f1_shrunk_just_above_limit_says_decreased(self):
        """F1: 許可リスト 550・実際 501 行（500 行超のまま）は「減った」で失敗する（境界）。"""
        self.big("app/app_context.gd", 501)
        self.pending(("F1", "app/app_context.gd", 550, "テスト"))
        violations = self.check().violations
        self.assertEqual(["F1"], [v.rule for v in violations])
        self.assertIn("550 行から 501 行に減った", violations[0].message)

    def test_explicit_missing_pending_path_fails(self):
        """--pending で明示したパスが無ければ失敗（PL1）。既定のパスが無いときだけ空として扱う。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        report = cd.run_check(self.root, os.path.join(self.root, "tools/typo.txt"))
        self.assertIn("PL1", self.rules_of(report))
        self.assertEqual(1, cd.main(["--root", self.root, "--pending", os.path.join(self.root, "tools/typo.txt")]))

    def test_main_prints_allowed(self):
        """main: 許容件数の行を出し、違反が無ければ 0 を返す。"""
        self.write("core/presentation/x.gd", "var h: HTTPRequest\n")
        self.big("app/app_context.gd", 550)
        self.pending(("H1", "core/presentation/x.gd", 1, "テスト"), ("F1", "app/app_context.gd", 550, "テスト"))
        import io
        from contextlib import redirect_stdout
        buf = io.StringIO()
        with redirect_stdout(buf):
            code = cd.main(["--root", self.root])
        out = buf.getvalue()
        self.assertEqual(0, code)
        self.assertIn("許可リストで許容 2 件（F1 1 ファイル・H1 1）", out)


class J1Tests(Case):
    """J1（日本語ハードコード検知。client-localization client_design.md 6 節 PR2）専用のテスト。

    SAMPLES 経由の汎用テスト（検出・一致/多い/少ない/削除）は Pending クラスで既にカバーされるので、
    ここでは J1 固有の判定（引用符の種類・コメント・ログ専用行・.tscn・対象ディレクトリ）だけを確かめる。
    """

    def check(self):
        return cd.run_check(self.root)

    def rules_of(self, report):
        return sorted(set(v.rule for v in report.violations))

    def test_single_and_double_quote_strings(self):
        """前提: シングルクォート・ダブルクォートの両方に日本語がある。 期待: J1 が 2 行とも検出される。"""
        self.write("contexts/a/presentation/x/x.gd",
                    "extends RefCounted\n"
                    "var a := \"日本語\"\n"
                    "var b := '日本語'\n")
        report = self.check()
        self.assertEqual([("J1", 2), ("J1", 3)], [(v.rule, v.line) for v in report.violations])

    def test_comment_only_is_ignored(self):
        """前提: 日本語がコメントの中だけにある。 期待: 違反なし（sanitize でコメントは除去済み）。"""
        self.write("contexts/a/presentation/x/x.gd",
                    "extends RefCounted\n# 日本語のコメント\nvar a := \"English only\"\n")
        self.assertEqual([], self.check().violations)

    def test_log_only_line_print_push_error_push_warning_excluded(self):
        """前提: print / push_error / push_warning だけの行に日本語がある。
        期待: 違反なし（ログ専用行。画面に出ないので対象外）。"""
        self.write("contexts/a/domain/x.gd",
                    "extends RefCounted\n"
                    "func f() -> void:\n"
                    "\tprint(\"日本語のログ\")\n"
                    "\tpush_error(\"日本語のエラーログ\")\n"
                    "\tpush_warning(\"日本語の警告ログ\")\n")
        self.assertEqual([], self.check().violations)

    def test_log_call_argument_passed_through_variable_is_detected(self):
        """前提: ログの引数になる文字列を、呼び出しとは別の行（戻り値・変数）に書く
        （check_master_data_use_case.gd の実例と同じ形）。
        期待: J1（同じ行に print 等の呼び出しが無いので、ログ専用行としては除外されない）。"""
        self.write("contexts/a/domain/use_cases/x_use_case.gd",
                    "extends RefCounted\n"
                    "func reason() -> String:\n"
                    "\treturn \"日本語の理由\"\n")
        self.assertEqual(["J1"], self.rules_of(self.check()))

    def test_tests_and_debug_are_excluded(self):
        """前提: tests/・debug/ の .gd に日本語がある。 期待: 違反なし（本番コードの規則。line_violations と同じ範囲）。"""
        self.write("tests/unit/x_test.gd", "var a := \"日本語\"\n")
        self.write("debug/x.gd", "var a := \"日本語\"\n")
        self.assertEqual([], self.check().violations)

    def test_tscn_text_title_placeholder_tooltip_detected(self):
        """前提: .tscn の text / title / placeholder_text / tooltip_text に日本語がある。
        期待: J1 が 4 件（対象の 4 プロパティすべてを拾う）。"""
        self.write("contexts/a/presentation/x/x.tscn",
                    '[node name="A" type="Label"]\n'
                    'text = "日本語"\n'
                    'title = "日本語"\n'
                    'placeholder_text = "日本語"\n'
                    'tooltip_text = "日本語"\n')
        report = self.check()
        self.assertEqual(["J1"] * 4, [v.rule for v in report.violations])
        self.assertEqual("contexts/a/presentation/x/x.tscn", report.violations[0].path)

    def test_tscn_other_properties_are_ignored(self):
        """前提: .tscn の対象外のプロパティ（name など）に日本語がある。 期待: 違反なし。"""
        self.write("contexts/a/presentation/x/x.tscn", 'name = "日本語"\n')
        self.assertEqual([], self.check().violations)

    def test_tscn_multiple_hits_on_one_line_count_as_one(self):
        """前提: 1 行に対象プロパティが 2 つある。 期待: J1 は 1 件（.gd の J1 と同じ、1 行 1 件の数え方）。"""
        self.write("contexts/a/presentation/x/x.tscn", 'text = "日本語" tooltip_text = "別の日本語"\n')
        report = self.check()
        self.assertEqual([("J1", 1)], [(v.rule, v.line) for v in report.violations])

    def test_tscn_tests_and_debug_and_outside_dirs_are_excluded(self):
        """前提: tests/・debug/・検査対象外ディレクトリ（other/）の .tscn に日本語がある。 期待: 違反なし。"""
        self.write("tests/unit/x.tscn", 'text = "日本語"\n')
        self.write("debug/x.tscn", 'text = "日本語"\n')
        self.write("other/x.tscn", 'text = "日本語"\n')
        self.assertEqual([], self.check().violations)

    def test_tscn_pending_matches_by_path(self):
        """前提: .tscn の J1 違反 1 件を許可リストに 1 件で載せる。 期待: 通り、許容件数に数えられる。"""
        self.write("contexts/a/presentation/x/x.tscn", 'text = "日本語"\n')
        self.pending(("J1", "contexts/a/presentation/x/x.tscn", 1, "テスト"))
        report = self.check()
        self.assertEqual([], report.violations)
        self.assertEqual({"J1": 1}, report.allowed)

    def pending(self, *rows):
        """許可リストを書く。rows は (規則ID, パス, 件数, 理由) のタプル（Pending クラスと同じ形式）。"""
        self.write("tools/dependency_pending.txt",
                    "# コメント\n\n" + "".join("\t".join(str(c) for c in r) + "\n" for r in rows))

    def test_qa_is_in_scope(self):
        """前提: qa/ の .gd に日本語がある。 期待: J1（設計 3-4 と同じく qa/ にも効かせる）。"""
        self.write("qa/error_report/x.gd", "var a := \"日本語\"\n")
        self.assertEqual(["J1"], self.rules_of(self.check()))


if __name__ == "__main__":
    unittest.main()
