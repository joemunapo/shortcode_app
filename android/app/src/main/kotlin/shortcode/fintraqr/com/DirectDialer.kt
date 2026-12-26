package shortcode.fintraqr.com

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.telecom.PhoneAccount
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import java.security.MessageDigest

/** One SIM that can place calls. [id] is a hash, never the SIM's own number. */
class DialSim(val id: String, val slot: Int, val carrier: String, val handle: PhoneAccountHandle) {
    fun toMap() = mapOf("id" to id, "slot" to slot, "carrier" to carrier)
}

/**
 * Runs a USSD code with ACTION_CALL. EcoCash and Android show their own
 * dialogs from there. This class never reads or answers them.
 */
class DirectDialer(private val activity: Activity) {
    private val telecom =
        activity.getSystemService(Context.TELECOM_SERVICE) as TelecomManager?
    private val telephony =
        activity.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager?

    val permissions = arrayOf(
        Manifest.permission.CALL_PHONE,
        Manifest.permission.READ_PHONE_STATE,
    )

    fun isGranted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    val canCall get() = isGranted(Manifest.permission.CALL_PHONE)

    /** False on tablets and phones without a usable SIM. */
    fun hasPhoneLine(): Boolean {
        val hasRadio = activity.packageManager
            .hasSystemFeature(PackageManager.FEATURE_TELEPHONY)
        val phone = telephony
        if (!hasRadio || phone == null) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return phone.simState != TelephonyManager.SIM_STATE_ABSENT
        }
        return (0 until phoneCount(phone)).any {
            phone.getSimState(it) != TelephonyManager.SIM_STATE_ABSENT
        }
    }

    private fun phoneCount(phone: TelephonyManager) =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            phone.activeModemCount
        } else {
            @Suppress("DEPRECATION")
            phone.phoneCount
        }

    /** Null when Android will not list the SIMs. The system then picks one. */
    @SuppressLint("MissingPermission")
    fun sims(): List<DialSim>? {
        if (!isGranted(Manifest.permission.READ_PHONE_STATE)) return null
        return try {
            telecom?.callCapablePhoneAccounts
                ?.filter { isSim(it) }
                ?.mapIndexed { index, handle ->
                    val account = telecom.getPhoneAccount(handle)
                    DialSim(
                        id = hash(handle.id),
                        slot = slotOf(handle) ?: index,
                        carrier = account?.label?.toString().orEmpty(),
                        handle = handle,
                    )
                }
                ?.sortedBy { it.slot }
        } catch (_: SecurityException) {
            null
        }
    }

    private fun isSim(handle: PhoneAccountHandle) = telecom?.getPhoneAccount(handle)
        ?.hasCapabilities(PhoneAccount.CAPABILITY_SIM_SUBSCRIPTION) == true

    @SuppressLint("MissingPermission")
    private fun slotOf(handle: PhoneAccountHandle): Int? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val subscription = telephony?.getSubscriptionId(handle) ?: return null
        val slot = SubscriptionManager.getSlotIndex(subscription)
        return if (slot >= 0) slot else null
    }

    private fun hash(id: String) = MessageDigest.getInstance("SHA-256")
        .digest(id.toByteArray())
        .take(8)
        .joinToString("") { "%02x".format(it) }

    @SuppressLint("MissingPermission")
    fun call(code: String, sim: DialSim?) {
        // fromParts encodes the trailing # as %23. Without that, the code is cut.
        val intent = Intent(Intent.ACTION_CALL, Uri.fromParts("tel", code, null))
        if (sim != null) {
            intent.putExtra(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, sim.handle)
        }
        activity.startActivity(intent)
    }
}
