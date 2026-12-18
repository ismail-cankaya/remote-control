package io.rcontrol.agent.screen

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class TextOpsTest {
    private fun key(k: Edit) = EditOp.Key(k)

    @Test
    fun insertReplacesSelection() {
        assertEquals("abcd" to 4, applyEdit("abc", 3, 3, EditOp.Insert("d")))
        assertEquals("aXc" to 2, applyEdit("abc", 1, 2, EditOp.Insert("X")))
        assertEquals("aXc" to 2, applyEdit("abc", 2, 1, EditOp.Insert("X")), "ters seçim")
        assertEquals("ğü" to 2, applyEdit("", -1, -1, EditOp.Insert("ğü")), "imleç yok: sona")
    }

    @Test
    fun backspaceAndDelete() {
        assertEquals("abc" to 0, applyEdit("abc", 0, 0, key(Edit.BACKSPACE)))
        assertEquals("ac" to 1, applyEdit("abc", 2, 2, key(Edit.BACKSPACE)))
        assertEquals("abc" to 3, applyEdit("abc", 3, 3, key(Edit.DELETE)))
        assertEquals("bc" to 0, applyEdit("abc", 0, 0, key(Edit.DELETE)))
        assertEquals("a" to 1, applyEdit("abc", 1, 3, key(Edit.BACKSPACE)), "seçim silinir")
        assertEquals("a" to 1, applyEdit("abc", 1, 3, key(Edit.DELETE)))
        // Vekil çift (emoji) tek karakter sayılır.
        assertEquals("a" to 1, applyEdit("a😀", 3, 3, key(Edit.BACKSPACE)))
        assertEquals("a" to 1, applyEdit("a😀", 1, 1, key(Edit.DELETE)))
    }

    @Test
    fun cursorMoves() {
        assertEquals("abc" to 0, applyEdit("abc", 0, 0, key(Edit.LEFT)))
        assertEquals("abc" to 1, applyEdit("abc", 2, 2, key(Edit.LEFT)))
        assertEquals("abc" to 3, applyEdit("abc", 3, 3, key(Edit.RIGHT)))
        assertEquals("abc" to 3, applyEdit("abc", 0, 0, key(Edit.END)))
        assertEquals("abc" to 0, applyEdit("abc", 2, 2, key(Edit.HOME)))
        assertEquals("abc" to 1, applyEdit("abc", 1, 3, key(Edit.LEFT)), "seçimde sol: başına")
        assertEquals("abc" to 3, applyEdit("abc", 1, 3, key(Edit.RIGHT)), "seçimde sağ: sonuna")
    }

    @Test
    fun enterInsertsNewline() {
        assertEquals("a\nb" to 2, applyEdit("ab", 1, 1, key(Edit.ENTER)))
    }

    @Test
    fun clickOnlyWhenArmedAndAllowed() {
        val allowed = setOf("com.android.systemui")
        assertTrue(shouldClick("com.android.systemui", 1_000, 5_000, allowed))
        assertFalse(shouldClick("com.android.systemui", 5_001, 5_000, allowed), "süre geçti")
        assertFalse(shouldClick("com.evil.app", 1_000, 5_000, allowed), "başka paket")
        assertFalse(shouldClick("com.android.systemui", 1_000, 0, allowed), "kurulmamış")
    }
}
