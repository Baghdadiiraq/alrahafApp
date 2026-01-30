// supabase/functions/send-notification/index.ts
import { serve } from "https://deno.land/std@0.192.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-client-info, apikey",
};

serve(async (req) => {
  // ✅ Handle CORS preflight بشكل صحيح
  if (req.method === "OPTIONS") {
    return new Response("ok", { 
      headers: corsHeaders 
    });
  }

  try {
    const { playerId, title, message } = await req.json();

    console.log("📨 بيانات الواردة:", { playerId, title, message });

    if (!playerId || !title || !message) {
      return new Response(
        JSON.stringify({ error: "جميع الحقول مطلوبة: playerId, title, message" }),
        { 
          status: 400, 
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    const ONESIGNAL_APP_ID = Deno.env.get("ONESIGNAL_APP_ID");
    const ONESIGNAL_API_KEY = Deno.env.get("ONESIGNAL_API_KEY");

    if (!ONESIGNAL_APP_ID || !ONESIGNAL_API_KEY) {
      return new Response(
        JSON.stringify({ error: "إعدادات الخادم غير مكتملة" }),
        { 
          status: 500, 
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    console.log("📤 إرسال إشعار إلى:", playerId);

    const oneSignalResponse = await fetch("https://api.onesignal.com/notifications", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${ONESIGNAL_API_KEY}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        app_id: ONESIGNAL_APP_ID,
        include_player_ids: [playerId],
        target_channel: "push",
        headings: { en: title },
        contents: { en: message },
      }),
    });

    const result = await oneSignalResponse.json();
    console.log("📨 رد OneSignal:", result);

    // معالجة خطأ "غير مشترك"
    if (result.errors && result.errors.includes("All included players are not subscribed")) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "PLAYER_NOT_SUBSCRIBED",
          message: "المستخدم غير مشترك في الإشعارات",
        }),
        { 
          status: 200, // استخدم 200 حتى لا يفشل الطلب
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    if (!oneSignalResponse.ok) {
      throw new Error(`خطأ OneSignal: ${JSON.stringify(result)}`);
    }

    return new Response(
      JSON.stringify({
        success: true,
        message: "تم إرسال الإشعار بنجاح",
        notificationId: result.id,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );

  } catch (error) {
    console.error("❌ خطأ في الـ Function:", error);
    return new Response(
      JSON.stringify({
        error: "فشل إرسال الإشعار",
        details: error.message,
      }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});