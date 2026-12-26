## モジュールの build(shared) に束で渡す共有の依存（client_design.md 2-4）。
##
## 目的: AppContext が先に作る共有の依存（ApiClient・Clock・保存先・マスターの保存実装）と、
##       組み立ての順序で先に作ったモジュールを、後のモジュールへ渡す。
## 注意:
##   - 他モジュールの UseCase を使うモジュール（例: login が player の ApplyLoginDataUseCase を使う）は、
##     ここに入っている先のモジュールの取得メソッドから受け取る。入れる順序は AppContext の組み立てが決める
##     （core → master_data → auth → player → information → gacha → login → mailbox →
##     notification → agreement）
##   - 値の入れ物だけ。処理は持たない
class_name ModuleShared
extends RefCounted

## 保存先のルート（末尾が "/" にそろえてある）
var root: String = ""
## 子 Node を足す先（ApiClient・ReverbClient の親 = AppContext）
var parent: Node
var api_client: ApiClient
var clock: SystemClock
var auth_token_repository: LocalAuthTokenRepository
var master_database: MasterDatabase
var master_storage: LocalMasterStorageRepository

# 組み立ての順序で先に作ったモジュール（後のモジュールが公開 UseCase・Repository を使うため）
var master_data: MasterDataModule
var auth: AuthModule
var player: PlayerModule
var information: InformationModule
var gacha: GachaModule
