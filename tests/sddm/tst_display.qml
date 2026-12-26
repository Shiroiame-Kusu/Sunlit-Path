// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../shared" as Sunlit

Item {
    width: 1024
    height: 720
    Sunlit.Screen {
        id: panel
        lockMode: true
        showClock: true
        userName: "Demo"
        batteryPercent: 70
    }
    TestCase {
        name: "DisplaySizing"
        when: windowShown

        function configure(w, h, dpi) {
            panel.width = w
            panel.height = h
            panel.displayDensity = dpi / 25.4
        }

        function test_samePixelWidthDifferentPanels() {
            for (const isLock of [true, false]) {
                panel.lockMode = isLock
                configure(2560, 1600, 189)
                compare(panel.clockSize, 204)
                compare(panel.avatarSize, 85)
                compare(panel.passwordField.font.pixelSize, 22)
                const sizes = [panel.clockSize, panel.avatarSize, panel.fieldWidth, panel.fieldHeight]
                configure(2560, 1440, 109)
                compare(panel.clockSize, 120)
                compare(panel.avatarSize, 50)
                compare(panel.fieldWidth, 168)
                compare(panel.passwordField.font.pixelSize, 13)
                const desktop = [panel.clockSize, panel.avatarSize, panel.fieldWidth, panel.fieldHeight]
                for (let i = 0; i < sizes.length; ++i) {
                    const ratio = (desktop[i] / 109) / (sizes[i] / 189)
                    verify(Math.abs(ratio - 1) < 0.04, "physical size mismatch for item " + i)
                }
            }
        }

        function test_densityUpdatesAndUserScale() {
            // Same panel at 1x and 1.5x, with Qt reporting logical pixels/mm.
            configure(2560, 1600, 189)
            const original = panel.clockSize
            configure(1707, 1067, 189 / 1.5)
            verify(Math.abs(panel.clockSize * 1.5 - original) <= 1)
            // A 218 PPI panel at 2x is already scaled by the compositor.
            configure(2560, 1440, 218 / 2)
            compare(panel.unit, 1)
            compare(panel.clockSize, 120)
            configure(5120, 2880, 218)
            compare(panel.unit, 2)
            compare(panel.clockSize, 240)
        }

        function test_unavailableDensityAndCompactLayout() {
            for (const badDpi of [0, -1, 30, 1550, NaN, Infinity]) {
                configure(3840, 2160, badDpi)
                compare(panel.unit, 1)
                compare(panel.clockSize, 120)
            }
            configure(640, 480, 240)
            verify(panel.clockSize <= 70)
            verify(panel.passwordField.font.pixelSize >= 13)
            verify(panel.fieldWidth <= panel.width - 36)
        }
    }
}
