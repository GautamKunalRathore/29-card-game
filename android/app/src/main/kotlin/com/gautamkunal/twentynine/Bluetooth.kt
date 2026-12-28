package com.gautamkunal.twentynine

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread

/**
 * Finds phones nearby and passes text messages between them over Bluetooth
 * Classic. Nothing here needs, or could use, the internet.
 *
 * All rules of the game live in Dart; this class only moves messages.
 */
// Every call that needs a permission is made after [prepare] was granted it,
// and catches the SecurityException in case it was taken away again.
@SuppressLint("MissingPermission")
class Bluetooth(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private companion object {
        /**
         * One service for each guest. Current phones accept several guests on
         * one service, some older ones only a single guest each.
         */
        val SERVICES = listOf(
            "6f1d2a90-29c4-4b7e-9a51-7d29a0c1e001",
            "6f1d2a90-29c4-4b7e-9a51-7d29a0c1e002",
            "6f1d2a90-29c4-4b7e-9a51-7d29a0c1e003",
        ).map(UUID::fromString)

        const val ASK_PERMISSION = 2901
        const val ASK_ACTIVITY = 2902
        const val VISIBLE_SECONDS = 300

        /** Far more than any message, but a limit for what a stranger may send. */
        const val MAX_MESSAGE = 256 * 1024
        const val MAX_WAITING = 200
    }

    private val main = Handler(Looper.getMainLooper())
    private val adapter: BluetoothAdapter? =
        (activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
    private val links = ConcurrentHashMap<Int, Link>()
    private val lastLink = AtomicInteger()
    private var sink: EventChannel.EventSink? = null
    private var servers = emptyList<BluetoothServerSocket>()
    private var hosting = false
    private var onPermission: (() -> Unit)? = null
    private var onActivity: ((Int) -> Unit)? = null

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BluetoothDevice.ACTION_FOUND, BluetoothDevice.ACTION_NAME_CHANGED -> {
                    @Suppress("DEPRECATION")
                    val device =
                        intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    device?.let(::found)
                }
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> emit("searched")
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, 0)
                    if (state != BluetoothAdapter.STATE_ON) return
                    // Switching Bluetooth off and on again closes the doors.
                    if (hosting) listen()
                    emit("on")
                }
            }
        }
    }

    init {
        MethodChannel(messenger, "twentynine/bluetooth").setMethodCallHandler(this)
        EventChannel(messenger, "twentynine/bluetooth/events").setStreamHandler(this)
        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothDevice.ACTION_NAME_CHANGED)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
        }
        // Only the system can send these, so other apps cannot fake them.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            @SuppressLint("UnspecifiedRegisterReceiverFlag")
            activity.registerReceiver(receiver, filter)
        }
    }

    fun dispose() {
        sink = null
        stopListening()
        stopSearch()
        links.values.forEach { it.drop() }
        try {
            activity.unregisterReceiver(receiver)
        } catch (_: IllegalArgumentException) {
            // It was never registered.
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun emit(kind: String, vararg values: Any?) {
        main.post { sink?.success(listOf(kind, *values)) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "prepare" -> prepare(call.argument<Boolean>("search") == true) { result.success(it) }
                "name" -> result.success(adapter?.name ?: Build.MODEL)
                "show" -> showPhone { result.success(it) }
                "listen" -> {
                    hosting = true
                    result.success(listen())
                }
                "stopListening" -> {
                    stopListening()
                    result.success(null)
                }
                "search" -> result.success(search())
                "stopSearch" -> {
                    stopSearch()
                    result.success(null)
                }
                "connect" -> connect(call.arguments as String) { result.success(it) }
                "send" -> {
                    links[call.argument<Int>("link")!!]?.send(call.argument<String>("text")!!)
                    result.success(null)
                }
                "close" -> {
                    links[call.arguments as Int]?.finish()
                    result.success(null)
                }
                "keepAwake" -> {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments as Boolean) {
                        activity.window.addFlags(flag)
                    } else {
                        activity.window.clearFlags(flag)
                    }
                    result.success(null)
                }
                "settings" -> {
                    val screen = if (call.arguments == "location") {
                        Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                    } else {
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", activity.packageName, null),
                        )
                    }
                    activity.startActivity(screen)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: SecurityException) {
            result.error("denied", e.message, null)
        }
    }

    // ------------------------------------------------ permission and power

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Asks for whatever is missing and answers "ready" or what is wrong. */
    private fun prepare(search: Boolean, done: (String) -> Unit) {
        val adapter = adapter ?: return done("unsupported")
        val modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
        val needed = when {
            modern -> listOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE,
            )
            search -> listOf(Manifest.permission.ACCESS_FINE_LOCATION)
            else -> emptyList()
        }
        ask(needed.filterNot(::granted)) {
            if (modern && !needed.all(::granted)) return@ask done("denied")
            // Android 11 and older only find new phones with location allowed
            // and switched on. Phones paired before can still be chosen.
            val answer = when {
                modern || !search -> "ready"
                !needed.all(::granted) -> "locationDenied"
                !locationOn() -> "locationOff"
                else -> "ready"
            }
            // The question whether to show the phone also switches it on.
            if (adapter.isEnabled || !search) return@ask done(answer)
            start(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)) { code ->
                if (code != Activity.RESULT_OK) return@start done("off")
                whenOn { on -> done(if (on) answer else "off") }
            }
        }
    }

    private fun locationOn(): Boolean {
        val manager = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) return manager.isLocationEnabled
        return manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    /** Lets phones nearby find this one. Answers for how many seconds. */
    private fun showPhone(done: (Int) -> Unit) {
        val adapter = adapter ?: return done(0)
        val question = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
            .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, VISIBLE_SECONDS)
        // The answer is the number of seconds, and RESULT_CANCELED is 0.
        start(question) { seconds ->
            if (seconds <= 0) return@start done(if (adapter.isEnabled) 0 else -1)
            whenOn { on -> done(if (on) seconds else -1) }
        }
    }

    /** Slow phones say yes before Bluetooth is really on. Waits up to 10 s. */
    private fun whenOn(tries: Int = 40, done: (Boolean) -> Unit) {
        when {
            adapter?.isEnabled == true -> done(true)
            tries == 0 -> done(false)
            else -> main.postDelayed({ whenOn(tries - 1, done) }, 250)
        }
    }

    private fun ask(permissions: List<String>, done: () -> Unit) {
        if (permissions.isEmpty()) return done()
        onPermission?.invoke()
        onPermission = done
        activity.requestPermissions(permissions.toTypedArray(), ASK_PERMISSION)
    }

    fun permissionAnswered(request: Int): Boolean {
        if (request != ASK_PERMISSION) return false
        val done = onPermission
        onPermission = null
        done?.invoke()
        return true
    }

    private fun start(intent: Intent, done: (Int) -> Unit) {
        onActivity?.invoke(Activity.RESULT_CANCELED)
        onActivity = done
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, ASK_ACTIVITY)
    }

    fun activityAnswered(request: Int, code: Int): Boolean {
        if (request != ASK_ACTIVITY) return false
        val done = onActivity
        onActivity = null
        done?.invoke(code)
        return true
    }

    // ------------------------------------------------------ finding phones

    private fun search(): Boolean {
        val adapter = adapter ?: return false
        stopSearch()
        adapter.bondedDevices?.forEach(::found)
        return adapter.startDiscovery()
    }

    private fun stopSearch() {
        try {
            if (adapter?.isDiscovering == true) adapter.cancelDiscovery()
        } catch (_: SecurityException) {
            // Without permission there is no search to stop.
        }
    }

    private fun found(device: BluetoothDevice) {
        try {
            // Leave out headphones, watches, televisions and the like.
            val kind = device.bluetoothClass?.majorDeviceClass
            val phone = kind == null ||
                kind == BluetoothClass.Device.Major.PHONE ||
                kind == BluetoothClass.Device.Major.COMPUTER ||
                kind == BluetoothClass.Device.Major.UNCATEGORIZED ||
                kind == BluetoothClass.Device.Major.MISC
            val name = device.name
            if (!phone || name.isNullOrBlank()) return
            val paired = device.bondState == BluetoothDevice.BOND_BONDED
            emit("found", device.address, name, paired)
        } catch (_: SecurityException) {
            // The permission was taken away during the search.
        }
    }

    // ---------------------------------------------------------- connecting

    /** Opens the doors for guests. They stay open until [stopListening]. */
    private fun listen(): Boolean {
        closeServers()
        val adapter = adapter ?: return false
        servers = SERVICES.mapNotNull { service ->
            try {
                adapter.listenUsingInsecureRfcommWithServiceRecord("29", service)
            } catch (_: IOException) {
                null
            }
        }
        for (server in servers) {
            thread(name = "29 door", isDaemon = true) {
                try {
                    while (true) open(server.accept())
                } catch (_: IOException) {
                    // The door was closed.
                }
            }
        }
        return servers.isNotEmpty()
    }

    private fun stopListening() {
        hosting = false
        closeServers()
    }

    private fun closeServers() {
        servers.forEach {
            try {
                it.close()
            } catch (_: IOException) {
                // It is of no use any more either way.
            }
        }
        servers = emptyList()
    }

    private fun connect(address: String, done: (Int?) -> Unit) {
        val adapter = adapter ?: return done(null)
        // Searching slows connections down so much that they fail.
        stopSearch()
        val device = adapter.getRemoteDevice(address)
        thread(name = "29 connect", isDaemon = true) {
            var link: Int? = null
            for (service in SERVICES) {
                var socket: BluetoothSocket? = null
                try {
                    socket = device.createInsecureRfcommSocketToServiceRecord(service)
                    socket.connect()
                    link = open(socket)
                    break
                } catch (_: IOException) {
                    socket?.close()
                } catch (_: SecurityException) {
                    break
                }
            }
            main.post { done(link) }
        }
    }

    private fun open(socket: BluetoothSocket): Int {
        val id = lastLink.incrementAndGet()
        val link = Link(id, socket)
        links[id] = link
        link.start()
        return id
    }

    /** One connected phone. Messages are text with their length in front. */
    private inner class Link(private val id: Int, private val socket: BluetoothSocket) {
        private val waiting = LinkedBlockingQueue<ByteArray>()
        private val closed = AtomicBoolean()

        fun start() {
            thread(name = "29 read $id", isDaemon = true) {
                try {
                    val input = DataInputStream(socket.inputStream.buffered())
                    while (true) {
                        val size = input.readInt()
                        if (size !in 1..MAX_MESSAGE) break
                        val bytes = ByteArray(size)
                        input.readFully(bytes)
                        emit("message", id, String(bytes, Charsets.UTF_8))
                    }
                } catch (_: IOException) {
                    // The other phone hung up or went out of reach.
                }
                drop()
            }
            thread(name = "29 write $id", isDaemon = true) {
                try {
                    val output = DataOutputStream(socket.outputStream.buffered())
                    while (true) {
                        val bytes = waiting.take()
                        if (bytes.isEmpty()) break
                        output.writeInt(bytes.size)
                        output.write(bytes)
                        output.flush()
                    }
                    // Give the last message time to leave the phone.
                    Thread.sleep(300)
                } catch (_: IOException) {
                    // As above.
                }
                drop()
            }
        }

        fun send(text: String) {
            // Somebody who has stopped reading is as good as gone.
            if (waiting.size > MAX_WAITING) return drop()
            waiting.add(text.toByteArray(Charsets.UTF_8))
        }

        /** Hangs up once everything sent so far is out. */
        fun finish() {
            waiting.add(ByteArray(0))
        }

        fun drop() {
            if (!closed.compareAndSet(false, true)) return
            links.remove(id)
            waiting.add(ByteArray(0))
            try {
                socket.close()
            } catch (_: IOException) {
                // It is closed enough.
            }
            emit("closed", id)
        }
    }
}
