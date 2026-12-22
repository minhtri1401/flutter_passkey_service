package com.example.flutter_passkey_service

import android.app.Activity
import android.content.Context
import android.os.Build
import androidx.credentials.CredentialManager
import androidx.credentials.SignalAllAcceptedCredentialIdsRequest
import androidx.credentials.SignalCredentialStateRequest
import androidx.credentials.SignalCurrentUserDetailsRequest
import androidx.credentials.SignalUnknownCredentialRequest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class PasskeyHostApiImpl(context: Context) : PasskeyHostApi {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val credentialManager = CredentialManager.create(context)
    private val passkeyService = PasskeyAuthServiceImpl(credentialManager)
    private val exceptionHandler = PasskeyExceptionHandler()
    private val slot = PendingRequestSlot()
    private var activity: Activity? = null
    
    fun setActivity(activity: Activity?) {
        this.activity = activity
    }
    
    /**
     * Registers a new passkey credential.
     * 
     * @param options The registration options from Flutter
     * @param callback Result callback to Flutter
     */
    override fun register(
        options: RegisterGenerateOptionData,
        callback: (Result<CreatePasskeyResponseData>) -> Unit
    ) {
        slot.beforeModal()
        scope.launch {
            try {
                // Get the current activity context
                val activityContext = getCurrentActivity() ?: throw IllegalStateException("No active activity found")
                
                // Use the passkey service to register
                passkeyService.register(options, activityContext).collect { result ->
                    callback(Result.success(result))
                }
            } catch (e: PasskeyOperationException) {
                // Convert to Flutter exception format
                val flutterException = PasskeyException(
                    errorType = e.passkeyException.errorType,
                    message = e.passkeyException.message,
                    details = e.passkeyException.details
                )
                callback(Result.failure(FlutterError("PASSKEY_ERROR", e.message, flutterException)))
            } catch (e: Exception) {
                val handledException = exceptionHandler.handleRegistrationException(e)
                val flutterException = PasskeyException(
                    errorType = handledException.passkeyException.errorType,
                    message = handledException.passkeyException.message,
                    details = handledException.passkeyException.details
                )
                callback(Result.failure(FlutterError("PASSKEY_ERROR", e.message, flutterException)))
            }
        }
    }
    
    /**
     * Authenticates with an existing passkey.
     * 
     * @param request The authentication request from Flutter
     * @param callback Result callback to Flutter
     */
    override fun authenticate(
        request: AuthGenerateOptionResponseData,
        callback: (Result<GetPasskeyAuthenticationResponseData>) -> Unit
    ) {
        slot.beforeModal()
        scope.launch {
            try {
                // Get the current activity context
                val activityContext = getCurrentActivity() ?: throw IllegalStateException("No active activity found")
                
                // Use the passkey service to authenticate
                passkeyService.authenticate(request, activityContext).collect { result ->
                    callback(Result.success(result))
                }
            } catch (e: PasskeyOperationException) {
                // Convert to Flutter exception format
                val flutterException = PasskeyException(
                    errorType = e.passkeyException.errorType,
                    message = e.passkeyException.message,
                    details = e.passkeyException.details
                )
                callback(Result.failure(FlutterError("PASSKEY_ERROR", e.message, flutterException)))
            } catch (e: Exception) {
                val handledException = exceptionHandler.handleAuthenticationException(e)
                val flutterException = PasskeyException(
                    errorType = handledException.passkeyException.errorType,
                    message = handledException.passkeyException.message,
                    details = handledException.passkeyException.details
                )
                callback(Result.failure(FlutterError("PASSKEY_ERROR", e.message, flutterException)))
            }
        }
    }
    
    override fun getClientCapabilities(): ClientCapabilities =
        PasskeyCapabilities.compute(Build.VERSION.SDK_INT)

    /**
     * Conditional create. Runs in its own cancellable job; a later modal request or another
     * conditional request cancels it, which completes the callback with
     * CONDITIONAL_CREATE_NOT_PERFORMED. The callback is invoked exactly once.
     */
    override fun registerConditionally(
        options: RegisterGenerateOptionData,
        callback: (Result<CreatePasskeyResponseData>) -> Unit
    ) {
        val replyOnce = ReplyOnce(callback)
        fun reply(result: Result<CreatePasskeyResponseData>) = replyOnce.reply(result)
        // ATOMIC: the body always starts, even if cancelled before first dispatch,
        // so the callback is never dropped.
        val job = scope.launch(start = CoroutineStart.ATOMIC) {
            try {
                val activityContext = getCurrentActivity() ?: throw IllegalStateException("No active activity found")
                passkeyService.registerConditionally(options, activityContext).collect { result ->
                    reply(Result.success(result))
                }
            } catch (e: Throwable) {
                val handled = exceptionHandler.handleConditionalCreateException(e)
                reply(Result.failure(FlutterError("PASSKEY_ERROR", handled.message, handled.passkeyException)))
            }
        }
        slot.startConditional(job)
        job.invokeOnCompletion { slot.finish(job) }
    }

    override fun signalUnknownCredential(
        rpId: String,
        credentialId: String,
        callback: (Result<Unit>) -> Unit
    ) = runSignal(callback) {
        SignalUnknownCredentialRequest(PasskeyJson.buildSignalUnknownJson(rpId, credentialId))
    }

    override fun signalAllAcceptedCredentials(
        rpId: String,
        userId: String,
        allAcceptedCredentialIds: List<String>,
        callback: (Result<Unit>) -> Unit
    ) = runSignal(callback) {
        SignalAllAcceptedCredentialIdsRequest(
            PasskeyJson.buildSignalAllAcceptedJson(rpId, userId, allAcceptedCredentialIds)
        )
    }

    override fun signalCurrentUserDetails(
        rpId: String,
        userId: String,
        name: String,
        displayName: String,
        callback: (Result<Unit>) -> Unit
    ) = runSignal(callback) {
        SignalCurrentUserDetailsRequest(
            PasskeyJson.buildSignalCurrentUserJson(rpId, userId, name, displayName)
        )
    }

    override fun signIn(
        passkey: AuthGenerateOptionResponseData?,
        password: Boolean,
        callback: (Result<SignInResponse>) -> Unit
    ) {
        slot.beforeModal()
        val replyOnce = ReplyOnce(callback)
        scope.launch {
            replyOnce.completeWith(
                mapError = { e -> flutterError(exceptionHandler.handleAuthenticationException(asException(e))) }
            ) {
                val activityContext = getCurrentActivity() ?: throw IllegalStateException("No active activity found")
                passkeyService.signIn(passkey, password, activityContext)
            }
        }
    }

    /** [request].domain and [request].title are Apple-only and ignored on Android. */
    override fun savePassword(
        request: SavePasswordRequest,
        callback: (Result<Unit>) -> Unit
    ) {
        slot.beforeModal()
        val replyOnce = ReplyOnce(callback)
        scope.launch {
            replyOnce.completeWith(
                mapError = { e -> flutterError(exceptionHandler.handleSavePasswordException(e)) }
            ) {
                val activityContext = getCurrentActivity() ?: throw IllegalStateException("No active activity found")
                passkeyService.savePassword(request, activityContext)
            }
        }
    }

    private fun asException(e: Throwable): Exception =
        e as? Exception ?: RuntimeException("Unexpected error", e)

    private fun flutterError(h: PasskeyOperationException) =
        FlutterError("PASSKEY_ERROR", h.message, h.passkeyException)

    /** Signals are not modal and need no Activity; the callback is invoked exactly once. */
    private fun runSignal(
        callback: (Result<Unit>) -> Unit,
        buildRequest: () -> SignalCredentialStateRequest
    ) {
        val replyOnce = ReplyOnce(callback)
        scope.launch {
            replyOnce.completeWith(
                mapError = { e ->
                    val h = exceptionHandler.handleSignalException(e)
                    FlutterError("PASSKEY_ERROR", h.message, h.passkeyException)
                }
            ) {
                passkeyService.signal(buildRequest())
            }
        }
    }

    /**
     * Gets the current activity context.
     */
    private fun getCurrentActivity(): Activity? {
        return activity ?: throw IllegalStateException("No active activity found. Make sure the plugin is properly attached to an activity.")
    }
}
