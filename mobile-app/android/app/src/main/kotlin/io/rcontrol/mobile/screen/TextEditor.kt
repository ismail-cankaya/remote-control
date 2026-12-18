package io.rcontrol.mobile.screen

import android.accessibilityservice.AccessibilityService
import android.os.Build
import android.os.Bundle
import android.view.accessibility.AccessibilityNodeInfo
import io.rcontrol.agent.screen.Edit
import io.rcontrol.agent.screen.EditOp
import io.rcontrol.agent.screen.applyEdit

/**
 * PC klavyesinden gelen metni ve düzenleme tuşlarını odaktaki alana uygular (ADR-0030 §7).
 * Parola alanının metni okunamadığı (maskeli) için yazılan, alan değişene kadar bellekte tutulur;
 * hiçbir metin günlüğe yazılmaz.
 */
object TextEditor {
    private var passwordField: Int? = null
    private var passwordText = ""

    @Synchronized
    fun apply(s: AccessibilityService, op: EditOp): Boolean {
        val node = s.rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return false
        if (!node.isEditable) return false
        if (op is EditOp.Key && op.k == Edit.ENTER) {
            if (Build.VERSION.SDK_INT >= 30 &&
                node.actionList.any { it.id == AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id }
            ) {
                return node.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            }
            if (!node.isMultiLine) return false
        }
        val password = node.isPassword
        val current: String
        val start: Int
        val end: Int
        if (password) {
            val key = node.hashCode()
            val shown = if (node.isShowingHintText) 0 else node.text?.length ?: 0
            // Başka alan ya da telefonda elle değiştirilmiş: tampon sıfırlanır.
            if (passwordField != key || shown != passwordText.length) {
                passwordField = key
                passwordText = ""
            }
            current = passwordText
            start = -1
            end = -1
        } else {
            current = if (node.isShowingHintText) "" else node.text?.toString().orEmpty()
            start = node.textSelectionStart
            end = node.textSelectionEnd
        }
        val (text, cursor) = applyEdit(current, start, end, op)
        if (text != current) {
            val ok = node.performAction(
                AccessibilityNodeInfo.ACTION_SET_TEXT,
                Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text) },
            )
            if (!ok) return false
            if (password) passwordText = text
        }
        node.performAction(
            AccessibilityNodeInfo.ACTION_SET_SELECTION,
            Bundle().apply {
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, cursor)
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, cursor)
            },
        )
        return true
    }
}
