## agreement の組み立て（規約の同意。client_design.md 2-4）。
class_name AgreementModule
extends RefCounted

var _fetch_pending_agreements_use_case: FetchPendingAgreementsUseCase
var _consent_agreement_use_case: ConsentAgreementUseCase
var _fetch_agreement_document_use_case: FetchAgreementDocumentUseCase


func build(shared: ModuleShared) -> void:
	var agreement_repository := AgreementApiRepository.new(shared.api_client)
	_fetch_pending_agreements_use_case = FetchPendingAgreementsUseCase.new(agreement_repository)
	_consent_agreement_use_case = ConsentAgreementUseCase.new(agreement_repository)
	_fetch_agreement_document_use_case = FetchAgreementDocumentUseCase.new(
		AgreementDocumentHttpRepository.new(shared.api_client)
	)


func fetch_pending_agreements_use_case() -> FetchPendingAgreementsUseCase:
	return _fetch_pending_agreements_use_case


func consent_agreement_use_case() -> ConsentAgreementUseCase:
	return _consent_agreement_use_case


func fetch_agreement_document_use_case() -> FetchAgreementDocumentUseCase:
	return _fetch_agreement_document_use_case
