package arbitro.android.hevy_dashboard_app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Rouverte depuis les apps récentes (ou recréée par le système), l'activité
        // reçoit à nouveau l'intent de partage d'origine : le CSV partagé autrefois
        // serait réimporté par-dessus un import plus récent. On le remplace par un
        // lancement normal avant que les plugins ne le lisent (dans super.onCreate).
        val launchedFromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if ((launchedFromHistory || savedInstanceState != null) && intent.action == Intent.ACTION_SEND) {
            intent = Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
        }
        super.onCreate(savedInstanceState)
    }
}
