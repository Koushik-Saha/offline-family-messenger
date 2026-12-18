package com.familycircle.app
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.Text
// Skeleton shell only — implement per README_ANDROID.md order. Not a working messenger yet.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState)
        setContent { Text("FamilyCircle (codename) Android skeleton — wire v2, signed envelopes, authenticated BLE hello. Build after iOS device tests pass. Need help one tap; I'm OK authenticated + rate-limited. Not an emergency service, not production security.") } }
}
