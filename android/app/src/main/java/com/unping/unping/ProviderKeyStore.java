
package com.unping.unping;

import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** Stores the user-provided API key encrypted with Android Keystore. */
public final class ProviderKeyStore {

    private static final String ANDROID_KEY_STORE = "AndroidKeyStore";
    private static final String PREFS = "unping_secure_settings";
    private static final int GCM_TAG_LENGTH = 128;

    private ProviderKeyStore() {}

    public static synchronized void save(
            Context context, String providerId, String apiKey
    ) throws Exception {

        if (apiKey == null || apiKey.trim().isEmpty()) {
            throw new IllegalArgumentException("API key is empty");
        }

        SecretKey secretKey = getOrCreateSecretKey(providerId);

        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, secretKey);

        byte[] encrypted = cipher.doFinal(
                apiKey.trim().getBytes(StandardCharsets.UTF_8)
        );

        String iv = Base64.encodeToString(cipher.getIV(), Base64.NO_WRAP);
        String data = Base64.encodeToString(encrypted, Base64.NO_WRAP);

        if (!preferences(context).edit()
                .putString(keyValue(providerId), iv + ":" + data)
                .commit()) {
            throw new IllegalStateException(
                    "Could not persist the encrypted API key"
            );
        }
    }

    public static synchronized String read(
            Context context, String providerId
    ) throws Exception {

        String stored = preferences(context)
                .getString(keyValue(providerId), null);

        if (stored == null || stored.isEmpty()) {
            return null;
        }

        int separator = stored.indexOf(':');

        if (separator <= 0 || separator == stored.length() - 1) {
            throw new IllegalStateException("Stored API key is corrupted");
        }

        byte[] iv = Base64.decode(
                stored.substring(0, separator), Base64.NO_WRAP
        );

        byte[] ciphertext = Base64.decode(
                stored.substring(separator + 1), Base64.NO_WRAP
        );

        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");

        cipher.init(
                Cipher.DECRYPT_MODE,
                getOrCreateSecretKey(providerId),
                new GCMParameterSpec(GCM_TAG_LENGTH, iv)
        );

        return new String(
                cipher.doFinal(ciphertext),
                StandardCharsets.UTF_8
        );
    }

    public static synchronized boolean hasKey(
            Context context, String providerId
    ) {
        String stored = preferences(context)
                .getString(keyValue(providerId), null);

        return stored != null && !stored.isEmpty();
    }

    public static synchronized void clear(
            Context context, String providerId
    ) throws Exception {

        if (!preferences(context).edit()
                .remove(keyValue(providerId))
                .commit()) {
            throw new IllegalStateException(
                    "Could not remove the encrypted API key"
            );
        }

        KeyStore keyStore = KeyStore.getInstance(ANDROID_KEY_STORE);
        keyStore.load(null);

        if (keyStore.containsAlias(keyAlias(providerId))) {
            keyStore.deleteEntry(keyAlias(providerId));
        }
    }

    private static SharedPreferences preferences(Context context) {
        return context.getApplicationContext().getSharedPreferences(
                PREFS, Context.MODE_PRIVATE
        );
    }

    private static SecretKey getOrCreateSecretKey(
            String providerId
    ) throws Exception {

        KeyStore keyStore = KeyStore.getInstance(ANDROID_KEY_STORE);
        keyStore.load(null);

        if (keyStore.containsAlias(keyAlias(providerId))) {
            java.security.Key storedKey =
                    keyStore.getKey(keyAlias(providerId), null);

            if (storedKey instanceof SecretKey) {
                return (SecretKey) storedKey;
            }
        }

        KeyGenerator generator = KeyGenerator.getInstance(
                KeyProperties.KEY_ALGORITHM_AES,
                ANDROID_KEY_STORE
        );

        generator.init(
                new KeyGenParameterSpec.Builder(
                        keyAlias(providerId),
                        KeyProperties.PURPOSE_ENCRYPT
                                | KeyProperties.PURPOSE_DECRYPT
                )
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(
                                KeyProperties.ENCRYPTION_PADDING_NONE
                        )
                        .setKeySize(256)
                        .setRandomizedEncryptionRequired(true)
                        .build()
        );

        return generator.generateKey();
    }

    // Provider-specific preference key.
    private static String keyValue(String providerId) {
        return "provider_api_key_" + normalizeProviderId(providerId);
    }

    // Provider-specific Android Keystore alias.
    private static String keyAlias(String providerId) {
        return "com.unping.provider."
                + normalizeProviderId(providerId) + ".key";
    }

    private static String normalizeProviderId(String providerId) {
        if (providerId == null || providerId.trim().isEmpty()) {
            throw new IllegalArgumentException(
                    "Provider ID cannot be empty"
            );
        }

        String normalized = providerId.trim().toLowerCase(
                java.util.Locale.ROOT
        );

        if (!normalized.matches("[a-z0-9_-]+")) {
            throw new IllegalArgumentException("Invalid provider ID");
        }

        return normalized;
    }
}
