package com.example.flutter_passkey_service

import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialNoCreateOptionException
import androidx.credentials.exceptions.CreateCredentialUnknownException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialInterruptedException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.domerrors.*
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import androidx.credentials.exceptions.publickeycredential.GetPublicKeyCredentialDomException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialRateLimitExceededException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialSecurityException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialStateProviderConfigurationException

/**
 * Custom exception class that wraps PasskeyException data and can be thrown.
 * This allows us to use Kotlin's exception handling while still maintaining
 * the structured data format for communication with Flutter.
 */
class PasskeyOperationException(
    val passkeyException: PasskeyException,
    message: String = passkeyException.message,
    cause: Throwable? = null
) : Exception(message, cause) {
    
    constructor(
        errorType: PasskeyErrorType,
        message: String,
        details: String? = null,
        cause: Throwable? = null
    ) : this(
        PasskeyException(
            errorType = errorType,
            message = message,
            details = details ?: ""
        ),
        message,
        cause
    )
}

/**
 * Exception handler for Passkey operations.
 *
 * This class provides centralized exception handling for all passkey-related operations,
 * converting various platform exceptions into standardized [PasskeyException] instances
 * that can be forwarded to Flutter with consistent error types and messages.
 */
class PasskeyExceptionHandler {

    /**
     * Handles exceptions thrown during passkey registration operations.
     *
     * @param exception The exception thrown during registration
     * @return A throwable [PasskeyOperationException] with structured error data
     */
    fun handleRegistrationException(exception: Exception): PasskeyOperationException {
        return when (exception) {
            is PasskeyOperationException -> exception

            is IllegalArgumentException -> PasskeyOperationException(
                errorType = PasskeyErrorType.INVALID_PARAMETERS,
                message = "Invalid input parameters provided for passkey registration",
                details = exception.message ?: "",
                cause = exception
            )

            is CreateCredentialCancellationException -> PasskeyOperationException(
                errorType = PasskeyErrorType.USER_CANCELLED,
                message = "User cancelled the passkey registration operation",
                details = exception.message ?: "",
                cause = exception
            )

            is CreatePublicKeyCredentialDomException -> {
                if (exception.message?.contains("Flow has timed out") == true) {
                    PasskeyOperationException(
                        errorType = PasskeyErrorType.USER_CANCELLED,
                        message = "User cancelled the passkey registration operation",
                        details = exception.message ?: "",
                        cause = exception
                    )
                } else {
                    handleDomException(exception.domError, exception, isRegistration = true)
                }
            }

            is SecurityException -> PasskeyOperationException(
                errorType = PasskeyErrorType.INSUFFICIENT_PERMISSIONS,
                message = "Insufficient permissions for passkey operation",
                details = exception.message ?: "",
                cause = exception
            )

            is CreateCredentialUnknownException -> PasskeyOperationException(
                errorType = PasskeyErrorType.UNKNOWN_ERROR,
                message = "Unknown registration error occurred",
                details = exception.message ?: "",
                cause = exception
            )

            else -> {
                if (exception.message == "Unable to create key during registration") {
                    PasskeyOperationException(
                        errorType = PasskeyErrorType.USER_CANCELLED,
                        message = "User cancelled the passkey registration operation",
                        details = exception.message ?: "",
                        cause = exception
                    )
                } else {
                    PasskeyOperationException(
                        errorType = PasskeyErrorType.UNEXPECTED_ERROR,
                        message = "Unexpected registration error: ${exception.message}",
                        details = exception.message ?: "",
                        cause = exception
                    )
                }
            }
        }
    }

    /**
     * Handles failures of saving a password. Own wording (never includes the password).
     * NoCreateOption means no provider accepts the password request (autofill off or no
     * password manager) -> OPERATION_NOT_SUPPORTED.
     */
    fun handleSavePasswordException(exception: Throwable): PasskeyOperationException {
        val details = exception.message ?: ""
        val (type, message) = when (exception) {
            is PasskeyOperationException -> return exception
            is CreateCredentialCancellationException ->
                PasskeyErrorType.USER_CANCELLED to "User cancelled saving the password"
            is CreateCredentialNoCreateOptionException ->
                PasskeyErrorType.OPERATION_NOT_SUPPORTED to "Saving the password failed: no provider can save passwords"
            is IllegalArgumentException ->
                PasskeyErrorType.INVALID_PARAMETERS to "Saving the password failed: invalid parameters"
            is SecurityException ->
                PasskeyErrorType.INSUFFICIENT_PERMISSIONS to "Saving the password failed: insufficient permissions"
            is CreateCredentialUnknownException ->
                PasskeyErrorType.UNKNOWN_ERROR to "Saving the password failed: unknown error"
            else -> PasskeyErrorType.UNEXPECTED_ERROR to "Saving the password failed: unexpected error"
        }
        return PasskeyOperationException(errorType = type, message = message, details = details, cause = exception)
    }

    /**
     * Handles failures of a conditional create. Everything except invalid parameters means
     * the conditional create was not performed (cancelled, no provider option, not allowed, ...).
     */
    fun handleConditionalCreateException(exception: Throwable): PasskeyOperationException {
        return when (exception) {
            is PasskeyOperationException -> exception

            is IllegalArgumentException -> PasskeyOperationException(
                errorType = PasskeyErrorType.INVALID_PARAMETERS,
                message = "Invalid input parameters provided for conditional passkey registration",
                details = exception.message ?: "",
                cause = exception
            )

            else -> PasskeyOperationException(
                errorType = PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED,
                message = "Conditional passkey creation was not performed",
                details = exception.message ?: "",
                cause = exception
            )
        }
    }

    /**
     * Handles exceptions thrown during passkey authentication operations.
     *
     * @param exception The exception thrown during authentication
     * @return A throwable [PasskeyOperationException] with structured error data
     */
    fun handleAuthenticationException(exception: Exception): PasskeyOperationException {
        return when (exception) {
            is PasskeyOperationException -> exception

            is IllegalArgumentException -> PasskeyOperationException(
                errorType = PasskeyErrorType.INVALID_PARAMETERS,
                message = "Invalid authentication parameters provided",
                details = exception.message ?: "",
                cause = exception
            )

            is GetCredentialCancellationException,
            is GetCredentialInterruptedException -> PasskeyOperationException(
                errorType = PasskeyErrorType.USER_CANCELLED,
                message = "User cancelled the authentication operation",
                details = exception.message ?: "",
                cause = exception
            )

            is GetPublicKeyCredentialDomException -> handleDomException(
                exception.domError,
                exception,
                isRegistration = false
            )

            is SecurityException -> PasskeyOperationException(
                errorType = PasskeyErrorType.INSUFFICIENT_PERMISSIONS,
                message = "Insufficient permissions for passkey operation",
                details = exception.message ?: "",
                cause = exception
            )

            is NoCredentialException -> PasskeyOperationException(
                errorType = PasskeyErrorType.NO_CREDENTIALS_AVAILABLE,
                message = "No passkey credentials available for authentication",
                details = exception.message ?: "",
                cause = exception
            )

            is CreateCredentialUnknownException -> PasskeyOperationException(
                errorType = PasskeyErrorType.UNKNOWN_ERROR,
                message = "Unknown authentication error occurred",
                details = exception.message ?: "",
                cause = exception
            )

            else -> PasskeyOperationException(
                errorType = PasskeyErrorType.UNEXPECTED_ERROR,
                message = "Unexpected authentication error: ${exception.message}",
                details = exception.message ?: "",
                cause = exception
            )
        }
    }

    /**
     * Handles failures of a WebAuthn Signal API call (including request JSON validation).
     */
    fun handleSignalException(exception: Throwable): PasskeyOperationException {
        val details = exception.message ?: ""
        val (type, message) = when (exception) {
            is PasskeyOperationException -> return exception
            is SignalCredentialRateLimitExceededException ->
                PasskeyErrorType.SYSTEM_ERROR to "Signal rate limit exceeded"
            is SignalCredentialSecurityException ->
                PasskeyErrorType.SECURITY_VIOLATION to "Signal request rejected for security reasons"
            is SignalCredentialStateProviderConfigurationException ->
                PasskeyErrorType.PLATFORM_NOT_SUPPORTED to "Credential provider does not support signals"
            is IllegalArgumentException ->
                PasskeyErrorType.INVALID_PARAMETERS to "Invalid signal parameters provided"
            else -> PasskeyErrorType.UNKNOWN_ERROR to "Unknown signal error occurred"
        }
        return PasskeyOperationException(
            errorType = type,
            message = message,
            details = details,
            cause = exception
        )
    }

    /**
     * Handles DOM exceptions by converting them to standardized passkey exceptions.
     *
     * All DOM exceptions are consolidated into specific error types with descriptive messages
     * based on the type of DOM error encountered.
     *
     * @param domError The DOM error from the credential manager
     * @param originalException The original exception that was thrown
     * @return A throwable [PasskeyOperationException] with DOM error details
     */
    private fun handleDomException(domError: DomError, originalException: Exception, isRegistration: Boolean): PasskeyOperationException {
        val errorMessage = originalException.message ?: ""
        val (errorType, message) = when (domError) {
            is AbortError -> PasskeyErrorType.USER_CANCELLED to "The passkey operation was aborted"
            is ConstraintError -> PasskeyErrorType.DOM_ERROR to "Passkey constraint validation failed"
            is DataCloneError -> PasskeyErrorType.DOM_ERROR to "Passkey data cannot be processed"
            is DataError -> PasskeyErrorType.INVALID_FORMAT to "Invalid passkey data provided"
            is EncodingError -> PasskeyErrorType.DOM_ERROR to "Passkey data encoding failed"
            is HierarchyRequestError -> PasskeyErrorType.DOM_ERROR to "Invalid passkey operation hierarchy"
            is InUseAttributeError -> PasskeyErrorType.DOM_ERROR to "Passkey attribute already in use"
            is InvalidCharacterError -> PasskeyErrorType.INVALID_FORMAT to "Invalid characters in passkey data"
            is InvalidStateError -> if (isRegistration) {
                PasskeyErrorType.EXCLUDE_CREDENTIALS_MATCH to "A passkey for this account already exists on this device"
            } else {
                PasskeyErrorType.DOM_ERROR to "Passkey operation in invalid state"
            }
            is InvalidNodeTypeError -> PasskeyErrorType.DOM_ERROR to "Invalid passkey node type"
            is InvalidModificationError -> PasskeyErrorType.DOM_ERROR to "Passkey cannot be modified"
            is NamespaceError -> PasskeyErrorType.DOM_ERROR to "Passkey namespace error"
            is NetworkError -> PasskeyErrorType.NETWORK_ERROR to "Network error during passkey operation"
            is NoModificationAllowedError -> PasskeyErrorType.DOM_ERROR to "Passkey modification not allowed"
            is NotReadableError -> PasskeyErrorType.DOM_ERROR to "Passkey data not readable"
            is NotAllowedError -> PasskeyErrorType.NOT_ALLOWED to "Passkey operation not allowed by platform"
            is NotFoundError -> PasskeyErrorType.CREDENTIAL_NOT_FOUND to "Passkey not found"
            is NotSupportedError -> PasskeyErrorType.OPERATION_NOT_SUPPORTED to "Passkey operation not supported"
            is OperationError -> PasskeyErrorType.DOM_ERROR to "Passkey operation failed internally"
            is OptOutError -> PasskeyErrorType.USER_OPTED_OUT to "User opted out of passkey operation"
            is QuotaExceededError -> PasskeyErrorType.SYSTEM_ERROR to "Passkey quota limit exceeded"
            is ReadOnlyError -> PasskeyErrorType.DOM_ERROR to "Passkey data is read-only"
            is SecurityError -> PasskeyErrorType.SECURITY_VIOLATION to "Passkey operation security violation"
            is SyntaxError -> PasskeyErrorType.INVALID_FORMAT to "Invalid passkey data format"
            is TimeoutError -> PasskeyErrorType.USER_TIMEOUT to "Passkey operation timed out"
            is TransactionInactiveError -> PasskeyErrorType.DOM_ERROR to "Passkey transaction not active"
            is UnknownError -> PasskeyErrorType.UNKNOWN_ERROR to "Unknown passkey operation error"
            is VersionError -> PasskeyErrorType.DOM_ERROR to "Passkey version incompatibility"
            is WrongDocumentError -> PasskeyErrorType.DOM_ERROR to "Passkey operation in wrong context"
            else -> PasskeyErrorType.DOM_ERROR to "Unrecognized passkey DOM error"
        }

        return PasskeyOperationException(
            errorType = errorType,
            message = message,
            details = errorMessage,
            cause = originalException
        )
    }
}
