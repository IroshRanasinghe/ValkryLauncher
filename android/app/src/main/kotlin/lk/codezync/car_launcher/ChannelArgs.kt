package lk.codezync.car_launcher

import io.flutter.plugin.common.MethodCall

/*
 * Numbers sent from Dart. Flutter sends a Dart int as an Integer when it fits
 * in 32 bits and as a Long when it doesn't, so `call.argument<Int>("x")` throws
 * "java.lang.Long cannot be cast to java.lang.Integer" as soon as a value is
 * big enough (an opaque ARGB colour, a time in milliseconds). These read any
 * Number, and leave out anything that isn't one.
 */

internal fun asInt(v: Any?): Int? = (v as? Number)?.toInt()

internal fun asLong(v: Any?): Long? = (v as? Number)?.toLong()

internal fun asDouble(v: Any?): Double? = (v as? Number)?.toDouble()

internal fun asIntList(v: Any?): List<Int>? = (v as? List<*>)?.mapNotNull { asInt(it) }

internal fun MethodCall.intArg(key: String): Int? = asInt(argument<Any>(key))

internal fun MethodCall.longArg(key: String): Long? = asLong(argument<Any>(key))

internal fun MethodCall.doubleArg(key: String): Double? = asDouble(argument<Any>(key))

internal fun MethodCall.intListArg(key: String): List<Int>? = asIntList(argument<Any>(key))
