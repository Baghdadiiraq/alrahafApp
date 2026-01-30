// supabase/functions/send-message-notification/index.ts
import { serve } from "https://deno.land/std@0.192.0/http/server.ts";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type"
};
serve(async (req)=>{
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: corsHeaders
    });
  }
  try {
    const { playerId, sender_type, sender_name, content } = await req.json();
    console.log("📨 البيانات الواردة:", {
      playerId,
      sender_type,
      sender_name,
      content
    });
    if (!playerId || !sender_type || !content) {
      return new Response(JSON.stringify({
        error: "الحقول مطلوبة: playerId, sender_type, content"
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json"
        }
      });
    }
    // تحديد العنوان حسب نوع المرسل
    let title = "رسالة جديدة";
    if (sender_type === "doctor") {
      title = sender_name ?? "الطبيب";
    } else if (sender_type === "admin") {
      title = "رسالة من الدعم";
    }else if (sender_type === "app") {
      title = "عيادات الرهف";
    }  else if (sender_type === "user") {
      return new Response(JSON.stringify({
        success: true,
        message: "تم تجاهل رسالة المستخدم"
      }), {
        status: 200,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json"
        }
      });
    }
    // مفاتيح OneSignal
    const ONESIGNAL_APP_ID = Deno.env.get("ONESIGNAL_APP_ID");
    const ONESIGNAL_API_KEY = Deno.env.get("ONESIGNAL_API_KEY");
    if (!ONESIGNAL_APP_ID || !ONESIGNAL_API_KEY) {
      return new Response(JSON.stringify({
        error: "إعدادات الخادم غير مكتملة"
      }), {
        status: 500,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json"
        }
      });
    }
    // إرسال الإشعار
    const oneSignalResponse = await fetch("https://api.onesignal.com/notifications", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${ONESIGNAL_API_KEY}`,
        "Content-Type": "application/json"
      },
      body: JSON.stringify({
        app_id: ONESIGNAL_APP_ID,
        include_player_ids: [
          playerId
        ],
        target_channel: "push",
        headings: {
          en: title
        },
        contents: {
          en: content
        }
      })
    });
    const result = await oneSignalResponse.json();
    console.log("📨 رد OneSignal:", result);
    return new Response(JSON.stringify({
      success: true,
      result
    }), {
      status: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json"
      }
    });
  } catch (error) {
    console.error("❌ خطأ:", error);
    return new Response(JSON.stringify({
      error: error.message
    }), {
      status: 500,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json"
      }
    });
  }
});
