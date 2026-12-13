import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const cors = {"Access-Control-Allow-Origin":"https://rgm-marketplace.vercel.app","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Content-Type":"application/json"};
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:cors});
Deno.serve(async(req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="POST")return reply({error:"Method not allowed"},405);
 const secret=Deno.env.get("PAYSTACK_SECRET_KEY"),url=Deno.env.get("SUPABASE_URL"),serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),anonKey=Deno.env.get("SUPABASE_ANON_KEY");
 if(!secret||!url||!serviceKey||!anonKey)return reply({error:"Payment provider is not configured"},503);
 const authHeader=req.headers.get("Authorization");if(!authHeader)return reply({error:"Sign in required"},401);
 const userClient=createClient(url,anonKey,{global:{headers:{Authorization:authHeader}}});
 const {data:auth,error:authError}=await userClient.auth.getUser();if(authError||!auth.user)return reply({error:"Invalid session"},401);
 let body:{order_id?:string;callback_url?:string};try{body=await req.json()}catch{return reply({error:"Invalid request body"},400)}
 if(!body.order_id)return reply({error:"Order ID is required"},400);
 const callback=body.callback_url||"https://rgm-marketplace.vercel.app/?payment=complete";
 if(!callback.startsWith("https://rgm-marketplace.vercel.app/"))return reply({error:"Invalid callback URL"},400);
 const admin=createClient(url,serviceKey);
 const {data:order,error}=await admin.from("orders").select("id,buyer_id,total_price,payment_method,payment_status,status").eq("id",body.order_id).eq("buyer_id",auth.user.id).single();
 if(error||!order)return reply({error:"Order not found"},404);
 if(order.payment_method!=="online"||order.payment_status==="paid"||["cancelled","rejected"].includes(order.status))return reply({error:"This order is not payable"},409);
 const amount=Math.round(Number(order.total_price)*100);if(!Number.isSafeInteger(amount)||amount<100)return reply({error:"Invalid order amount"},400);
 const response=await fetch("https://api.paystack.co/transaction/initialize",{method:"POST",headers:{Authorization:"Bearer "+secret,"Content-Type":"application/json"},body:JSON.stringify({email:auth.user.email,amount,currency:"NGN",callback_url:callback,metadata:{order_id:order.id,buyer_id:auth.user.id}})});
 const result=await response.json();if(!response.ok||!result.status||!result.data?.reference||!result.data?.authorization_url)return reply({error:result.message||"Could not initialize Paystack payment"},502);
 const {error:saveError}=await admin.from("orders").update({payment_reference:result.data.reference}).eq("id",order.id);if(saveError)return reply({error:"Could not save payment reference"},500);
 return reply({authorization_url:result.data.authorization_url,reference:result.data.reference});
});