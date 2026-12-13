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
 let body:{reference?:string};try{body=await req.json()}catch{return reply({error:"Invalid request body"},400)}
 if(!body.reference)return reply({error:"Payment reference is required"},400);
 const admin=createClient(url,serviceKey);
 const {data:order,error}=await admin.from("orders").select("id,buyer_id,total_price,payment_method,payment_status,payment_reference").eq("payment_reference",body.reference).single();
 if(error||!order||order.buyer_id!==auth.user.id)return reply({error:"Payment reference not found for this account"},404);
 if(order.payment_status==="paid")return reply({success:true,already_verified:true,order_id:order.id});
 const response=await fetch("https://api.paystack.co/transaction/verify/"+encodeURIComponent(body.reference),{headers:{Authorization:"Bearer "+secret}});
 const result=await response.json();if(!response.ok||!result.status||result.data?.status!=="success")return reply({error:"Paystack has not confirmed this payment"},402);
 const expected=Math.round(Number(order.total_price)*100);
 if(result.data.amount!==expected||result.data.currency!=="NGN"||result.data.metadata?.order_id!==order.id||result.data.metadata?.buyer_id!==auth.user.id)return reply({error:"Payment details do not match this order"},409);
 const {error:updateError}=await admin.from("orders").update({payment_status:"paid",paid_at:new Date().toISOString()}).eq("id",order.id);
 if(updateError)return reply({error:"Payment was verified but order update failed"},500);
 return reply({success:true,order_id:order.id});
});