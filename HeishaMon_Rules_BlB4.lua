on System#Boot then
	print('BLB Heishamon_rules_2612.14.lua');
	#chStateMin = -1;
	#chEnableChangeTime = -1;
	#otCHOffStartTime = -1;
	#cpFreqTarget = -1;
	#cpRunSec = -1;
	#cpRunMin = -1;
	#clEnable = -1;
	#hwTemp = -1;
	#hwAnticipationStartTime = -1;
	#hwAnticipation = 0;
	#hwComfortDay = 4;
	#hwState = -1;
	#hwNextForce = 0;
	#hwSterilizationDay = 7;
	#hpHeatingMode = -1;
	#qmReq = -1;
	#rtDelta = 0;
	#rtHighStartTime = -1;
	#rtUpperThreshold = 0.21;
	#pcIntegral = 0;
	#pcRtPrev = -1;
	#pcRtTrend = 0;
	#pcCorrection = 0;
	#pcStepTime = -1;
	gpio(34, 0);
	gpio(35, 0);

	gpio(36, 0);
	setTimer(1,10);
end

on timer=1 then
	if isset(@Heatpump_State) && isset(@Operating_Mode_State) && isset(@Outside_Temp) && isset(@Z1_Heat_Request_Temp) && isset(@Compressor_Freq) && isset(?roomTempSet) && isset(?roomTemp) && isset(?chEnable) then
		#Time = %day * 1440 + %hour * 60 + %minute;
		#cpStateChangeTime = #Time;
		#chEnableChangeTime = #Time;
		#hpStateReq = @Heatpump_State;
		#hpModeReq = @Operating_Mode_State;
		#hpOutsideTemp = @Outside_Temp;
		#rtSetpoint = min(max(?roomTempSet, 10), 22);
		#rtTemp = ?roomTemp;
		#wcTarget = @Z1_Heat_Request_Temp;
		if @Compressor_Freq > 18 then
			#cpState = 2;
			#pcStepTime = #Time;
			#cpRunSec = 1999;
		else
			#cpState = 0;
		end
		if @ThreeWay_Valve_State then
			#hwState = 3;
		end
		#chEnable = ?chEnable;
		#hwTempLast = @DHW_Temp;
		#hwTemp = @DHW_Temp;
		setTimer(2,10);
		setTimer(3,25);
		setTimer(4,30);
		setTimer(5,35);
		setTimer(6,47);
		setTimer(7,45);
		setTimer(8,50);
		setTimer(9,55);
		setTimer(10,22);
	else
		print('timer=1: waiting for HP / OT values');
		setTimer(1,5);
	end
end

on timer=2 then
	setTimer(2,60);
	if floor(#Time / 1440) != %day then
		gpio(34, 0);
		#hwAnticipationStartTime = -1;
		#hwAnticipation = 0;
	end
	#Time = %day * 1440 + %hour * 60 + %minute;
	$cpElapsedMin = (#Time - #cpStateChangeTime + 10080) % 10080;
	if @Compressor_Freq > 10 then
		#cpRunMin = $cpElapsedMin;
	else
		#cpRunMin = 0 - $cpElapsedMin;
	end
end

on @Compressor_Freq then
	if @Compressor_Freq > 10 && #cpState == 0 then
		#cpStateChangeTime = #Time;
		#cpState = 1;
		#cpRunSec = 0;
		#cpRunMin = 0;
		#pcStepTime = -1;
		setTimer(11,1);
	elseif @Compressor_Freq < 10 && #cpState > 0 then
		#cpStateChangeTime = #Time;
		#cpState = 0;
		#cpRunMin = 0;
		#taDeltaSec = 0;
		#pcStepTime = -1;
	end
end

on @Main_Outlet_Temp then
    print('DEBUG TOP6: #Time = ', #Time);
    print('DEBUG TOP6: isset(#Time) = ', isset(#Time));
    if isset(#Time) then
        print('DEBUG TOP6: calling TaShift');
        TaShift();
    else
        print('DEBUG TOP6: TaShift skipped');
    end
end

on timer=3 then
	if #cpRunSec < 150 || #taDeltaSec > 0 then
		setTimer(3,15);
	else
		setTimer(3,60);
	end
	TaShift();
end

on TaShift then
	print('DEBUG: TaShift entered');
	if @Defrosting_State == 1 then
		#pcStepTime = -1;
	end
	#taDefrostAllowed = @Defrosting_State == 0 || (@Pump_Flow > 5 && @Pump_Flow < 30);
	if #hpHeatingMode == 1 && @ThreeWay_Valve_State == 0 && #hwState < 2 && #taDefrostAllowed == 1 then
		if #cpState > 0 then
			$wcAdjusted = #wcTarget + min(max(@Z2_Heat_Request_Temp - 20,-5), 5);
			#taDelta = @Main_Outlet_Temp - @Z1_Heat_Request_Temp;
			if #hpOutsideTemp > 7 && #cpRunSec < 130 && #cpRunSec != -1 then
				#taShift = ceil(@Main_Outlet_Temp) - 3 - $wcAdjusted;
			elseif @Compressor_Freq < 21 && max(#pcCorrection,
				ceil(@Main_Outlet_Temp - 1.9 - $wcAdjusted)) < #taShift then
				print('no #taShift required');
			else
				#taShift = max(#pcCorrection,ceil(@Main_Outlet_Temp - 1.9 - $wcAdjusted));
			end
			if #taDelta < 2 then
				#taDeltaSec = 0;
			elseif #taDeltaSec == 0 then
				#taDeltaSec = 10;
				setTimer(12,10);
			elseif #taDeltaSec >= 80 then
				#taShift = ceil(@Main_Outlet_Temp - 1.8 - $wcAdjusted);
			end
			if #taDelta >= 3 then
				#taShift = ceil(@Main_Outlet_Temp - 1.8) - $wcAdjusted;
			end
		elseif (%hour < 7 || %hour > 22 || #rtDelta > #rtUpperThreshold || @Main_Inlet_Temp > 25) then
			#taShift = -5;
		elseif #cpRunMin > (-2 * #hpOutsideTemp - 30) && (#rtDelta > 0.1 || (#rtDelta > -0.15 && #taShift == -5)) then
			#taShift = -5;
		else
			#taShift = 0;
		end
		#taShift = min(max(#taShift, -5), 5);
		#taZ1ReqTemp = coalesce($wcAdjusted, #wcTarget) + #taShift;
		if #cpState > 0 then
			#taZ1ReqTemp = min(#taZ1ReqTemp, max($wcAdjusted - 5, ceil(@Main_Outlet_Temp) - 1));
		end
		TaShift2($wcAdjusted);
	end
end

on timer=4 then
	setTimer(4,60);
	if @Sterilization_State == 0 && #hwState < 2 then
		if #hpHeatingMode == 1 && @ThreeWay_Valve_State == 0 && @Defrosting_State == 0 then
			$chOverNight = %hour > 22 || %hour < 3;
			$chRestartAllowed = #chEnable && #chStateMin > 60 && #cpRunMin < -60 && $chOverNight != 1;

			$rtStartDelta = #rtDelta;
			if gpio(36) == 1 then
				$rtStartDelta = #rtDelta + 0.3;
			end
			if #chEnable == 1 && ((($rtStartDelta < #rtUpperThreshold || %hour == 7) && #hpOutsideTemp < 11) || ($rtStartDelta < 1 && #hpOutsideTemp < 2) || $rtStartDelta < 0 || ($chRestartAllowed == 1 && $rtStartDelta < 2)) && #hpStateReq != 1 then
				#hpStateReq = 1;

			elseif ((#rtHighStartTime >= 0 && (#Time - #rtHighStartTime + 10080) % 10080 >= 10 && %hour >= 9) || #rtDelta > 1.5 || (#chEnable == 0 && #chStateMin < -30)) && (#cpRunMin > 60 || #cpState == 0 || $chOverNight) && (#hpOutsideTemp > 4 || (#chEnable == 0 && $chOverNight)) && $chRestartAllowed == 0 && #hpStateReq != 0 then
				#hpStateReq = 0;
				if #hpModeReq != 0 && #hpModeReq != 3 then
					#hpModeReq = 0;
				end
			end
		end

		$clEnable = max(round(#clEnable),0);
		if $clEnable == 1 then
			#hpModeReq = 1;
			#hpStateReq = 1;
			$clOffset = 0;
			if #cpState == 1 then
				$clReqTempMin = min(round(@Main_Outlet_Temp), 19);
			else
				$clReqTempMin = 0;
				if @Main_Outlet_Temp > (@Main_Target_Temp + 3) then
					$clOffset = -2;
				end
			end

			$clReqTemp = max((?coolingControl + $clOffset), 12, $clReqTempMin);
			if @Z1_Cool_Request_Temp != $clReqTemp then
				@SetZ1CoolRequestTemperature = $clReqTemp;
			end
		elseif $clEnable == 0 && #hpModeReq == 1 && #hwState < 2 && #cpState == 0 then
			#hpModeReq = 0;
			#hpStateReq = 0;
		end
	end
end

on timer=5 then
	setTimer(5,900);
	DHW(1);
end

on DHW($hwPeriodic) then
	$hwAction = 0;
	$hwScheduledAnticipation = 0;
	if @Defrosting_State == 0 && ?dhwEnable && ($hwPeriodic == 1 || (%hour == 12 && isset(@DHW_Temp) && isset(@DHW_Target_Temp) && isset(@DHW_Heat_Delta))) then
		$hwStartHour = 13;
		if (%month > 3 && %month < 9) && %hour == 8 && #hpOutsideTemp > 20 then
			$hwStartHour = 8;
		elseif #hpOutsideTemp < 4 then
			$hwStartHour = 0;
		end
		$hwTarget = @DHW_Target_Temp;
		if $hwTarget == 49 then
			$hwTarget = 50;
		end
		$hwScheduleEligible = (%day == #hwSterilizationDay && @DHW_Temp < 50) || (((%day == #hwComfortDay && gpio(34) != 1) || gpio(35) == 1) && @DHW_Temp < ($hwTarget - 3)) || (@DHW_Temp < ($hwTarget + @DHW_Heat_Delta));
		$hwScheduledAnticipation = %hour == 12 && $hwStartHour == 13 && $hwScheduleEligible;
	end
	if $hwPeriodic == 1 && @Defrosting_State == 0 && ?dhwEnable then
		$hwDeepLow = @DHW_Temp <= ($hwTarget + @DHW_Heat_Delta - 10);
		$hwLowOrDrop = @DHW_Temp <= ($hwTarget + @DHW_Heat_Delta - 5) || @DHW_Temp < (#hwTempLast - 5);
		if #hwState < 1 && @ThreeWay_Valve_State == 0 && (($hwDeepLow) || (%hour >= 9 && ($hwLowOrDrop)) || (%hour == $hwStartHour && ($hwScheduleEligible))) then
			$hwAction = 1;
		elseif #hwState > 0 && #hwState < 3 then
			if %day > (#hwSterilizationDay - 2) && @ThreeWay_Valve_State == 1 && #cpState > 0 && @Sterilization_State != 1 then
				@SetForceSterilization = 1;
				#hwSterilizationDay = #hwSterilizationDay + 10;
			elseif #hwNextForce == 0 && @DHW_Target_Temp != 49 && @ThreeWay_Valve_State == 0 && @DHW_Temp >= @DHW_Target_Temp && @Defrosting_State == 0 && @Sterilization_State == 1 then
				#hwState = 1;
			elseif #hwNextForce == 0 && @DHW_Target_Temp != 49 && @ThreeWay_Valve_State == 0 && @DHW_Temp >= @DHW_Target_Temp && @Defrosting_State == 0 && @Sterilization_State == 0 then
				$hwAction = 2;
			end
		end
	end
	if $hwPeriodic == 0 && @Defrosting_State == 0 && ?dhwEnable then
		if #hwState == 2 && #hwNextForce > 0 then
			if @DHW_Target_Temp == 49 then
				@SetDHWTemp = 50;
			end
			if @ThreeWay_Valve_State == 1 || @Sterilization_State == 1 || (@DHW_Target_Temp == 50 && @DHW_Temp >= 50) then
				#hwNextForce = 0;
			elseif #hwNextForce >= 40 then
				print('DHW Next: timeout');
				$hwAction = 3;
			else
				if @DHW_Target_Temp == 50 && @Heatpump_State == 1 && @Operating_Mode_State == #hpModeReq && @Force_DHW_State == 0 && #hwNextForce % 4 == 1 then
					@SetForceDHW = 1;
					print('DHW Next: ForceDHW sent');
				end
				#hwNextForce = #hwNextForce + 1;
			end
		elseif #hwNextForce == -1 then
			if @DHW_Target_Temp == 49 then
				@SetDHWTemp = 50;
			else
				#hwNextForce = 0;
			end
		elseif @DHW_Target_Temp == 49 then
			if #hwState > 0 || @ThreeWay_Valve_State == 1 then
				@SetDHWTemp = 50;
			elseif isset(@DHW_Temp) && #cpState == 0 && @Compressor_Freq == 0 && @Sterilization_State == 0 && #hpStateReq == @Heatpump_State && #hpModeReq == @Operating_Mode_State then
				if @DHW_Temp >= 50 then
					@SetDHWTemp = 50;
					print('DHW Next: tank already at target');
				else
					$hwAction = 1;
				end
			end
		end
	end
	if $hwPeriodic == 0 && #hwState == 3 && @ThreeWay_Valve_State == 0 && @Defrosting_State == 0 && @Sterilization_State == 0 then
		$hwAction = 2;
	end
	if $hwAction == 1 then
		#hwAnticipationStartTime = -1;
		#hwAnticipation = 0;
		#hwNextForce = 0;
		if @DHW_Target_Temp == 49 then
			#hwNextForce = 1;
			@SetDHWTemp = 50;
			print('DHW Next: request accepted');
		end
		gpio(35, 0);
		#hwState = 2;
		if @Operating_Mode_State == 0 then
			#hpModeReq = 4;
		elseif @Operating_Mode_State == 1 then
			#hpModeReq = 5;
		else
			#hpModeReq = 3;
		end
		#hpStateReq = 1;
	elseif $hwAction == 2 || $hwAction == 3 then
		#hpModeReq = @Operating_Mode_State;
		if #hpModeReq == 4 || #hpModeReq == 3 then
			#hpModeReq = 0;
		elseif #hpModeReq == 5 then
			#hpModeReq = 1;
		end
		#hpStateReq = #cpState > 0;
		#hwState = 0;
		#pcStepTime = -1;
		#taDeltaSec = 0;
		#taDelta = 0;
		#hwNextForce = 0;
		if $hwAction == 3 && @DHW_Target_Temp == 49 then
			#hwNextForce = -1;
		end
	end
	if $hwPeriodic == 1 && @Defrosting_State == 0 && ?dhwEnable then
		if %day == (#hwSterilizationDay - 10) && %hour > 15 then
			#hwSterilizationDay = #hwSterilizationDay - 10;
		end
		#hwTempLast = @DHW_Temp;
	end
	#hwAnticipation = 0;
	if #hwState < 1 && @ThreeWay_Valve_State == 0 && @Sterilization_State == 0 && @Defrosting_State == 0 && ?dhwEnable && @Operating_Mode_State == 0 && #hpModeReq == 0 && #chEnable == 1 && #rtSetpoint >= 17 && %hour >= 7 && %hour <= 22 && isset(@DHW_Temp) && isset(@DHW_Target_Temp) && isset(@DHW_Heat_Delta) && @DHW_Temp > 0 then
		#hwAnticipation = $hwScheduledAnticipation || (#hwAnticipationStartTime >= 0 && #Time >= #hwAnticipationStartTime && #Time < #hwAnticipationStartTime + 90);
	end
end

on timer=6 then
	setTimer(6, 60);
	$puLimitCheck = 0;
	$puMaxDuty = 102 - 4 * @Heat_Delta;
	if @ThreeWay_Valve_State == 1 then
		$puMaxDuty = 140;
		if (@Sterilization_State == 0 && @DHW_Temp > @DHW_Target_Temp) || (@Sterilization_State == 1 && @DHW_Temp > 57) then
			$puMaxDuty = $puMaxDuty - 10;
		end
	elseif @Operating_Mode_State == 1 then
		$puMaxDuty = 92;
	elseif @Heatpump_State == 1 then
		if @Compressor_Freq == 0 && @Defrosting_State != 1 then
			$puMaxDuty = 112 - 4 * @Heat_Delta;
		else
			$puFlowTarget = min(max(ceil(10 + (11 - #hpOutsideTemp) * 6 / 14), 10), 16);
			if @Pump_Flow > 1 && @Pump_Flow < 8 && $puMaxDuty <= @Max_Pump_Duty then
				$puMaxDuty = @Max_Pump_Duty + 1;
			else
				$puMaxDuty = 55 + floor($puFlowTarget * 3);
				if (@Pump_Speed / @Pump_Flow) > 145 then
					if @Pump_Flow > 8 then
						$puMaxDuty = @Max_Pump_Duty - 1;
					else
						$puMaxDuty = @Max_Pump_Duty;
					end
				end
			end
			if @Defrosting_State == 0 && @Pump_Flow >= 8 then
				$puLimitCheck = 1;
			end
		end
	end
	$puMaxDuty = max($puMaxDuty, 82);

	if @Max_Pump_Duty != $puMaxDuty && ($puLimitCheck == 0 || @Pump_Duty >= min(@Max_Pump_Duty, $puMaxDuty)) then
    		@SetMaxPumpDuty = $puMaxDuty;
	end
end

on timer=7 then
	setTimer(7,120);
	#cpFreqTarget = min(max(ceil(24 + (6 - #hpOutsideTemp) * 30 / 9), 24), 54);
	if @Defrosting_State == 1 || #cpState < 1 || #cpRunMin < 5 || %hour < 7 || @Operating_Mode_State == 1 then
		#qmReq = 3;
	elseif @Compressor_Freq < #cpFreqTarget || (#qmReq == 0 && @Compressor_Freq < #cpFreqTarget + 6) then
		#qmReq = 0;
	elseif @Compressor_Freq < #cpFreqTarget + 6 || (#qmReq == 1 && @Compressor_Freq < #cpFreqTarget + 12) then
		#qmReq = 1;
	elseif @Compressor_Freq < #cpFreqTarget + 26 || (#qmReq == 2 && @Compressor_Freq < #cpFreqTarget + 32) then
		#qmReq = 2;
	else
		#qmReq = 3;
	end
	$qmDHWOffset = 0;
	if #qmReq > 0 && @ThreeWay_Valve_State && %hour > 9 && %hour < 17 then
		$qmDHWOffset = -1;
	end
	if @Buffer_Tank_Delta < 4 then
		@SetQuietMode = @Buffer_Tank_Delta;
	elseif #qmReq != @Quiet_Mode_Level then
		@SetQuietMode = #qmReq + $qmDHWOffset;
	end
end

on timer=8 then
	setTimer(8,30);
	?outletTemp = round(@Main_Outlet_Temp);
	?inletTemp = round(@Main_Inlet_Temp);
	?outsideTemp = round(#hpOutsideTemp);
	?dhwTemp = round(@DHW_Temp);
	?dhwSetpoint = @DHW_Target_Temp;
	#clEnable = min(max(#clEnable + 0.2 * (?CoolingEnable - 0.5), 0), 1);
	#rtSetpoint = min(max(?roomTempSet, 10), 22);
	#rtTemp = ?roomTemp;
	#rtDelta = #rtTemp - #rtSetpoint;
	if isset(@DHW_Temp) && @DHW_Temp > 0 && isset(@DHW_Target_Temp) && isset(@DHW_Heat_Delta) then
		$hwTempPrev = #hwTemp;
		if isset(#hwTemp) && #hwTemp > 0 then
			#hwTemp = (#hwTemp * 19 + @DHW_Temp) / 20;
		else
			#hwTemp = @DHW_Temp;
		end
		$hwTrigger = @DHW_Target_Temp + @DHW_Heat_Delta - 5;
		if @DHW_Target_Temp == 49 then
			$hwTrigger = $hwTrigger + 1;
		end
		if #hwState >= 1 || @ThreeWay_Valve_State != 0 || @Sterilization_State != 0 || ?dhwEnable == 0 || #hwTemp > $hwTrigger + 1.8 || (#hwAnticipationStartTime >= 0 && #Time >= #hwAnticipationStartTime + 90) then
			#hwAnticipationStartTime = -1;
		elseif #hwAnticipationStartTime < 0 && %hour >= 5 && %hour < 19 && isset($hwTempPrev) && $hwTempPrev > $hwTrigger + 1.2 && #hwTemp <= $hwTrigger + 1.2 && @DHW_Temp == $hwTrigger + 1 then
			#hwAnticipationStartTime = #Time + 180;
		end
	else
		#hwTemp = -1;
		#hwAnticipationStartTime = -1;
	end
	$rtStopThreshold = #rtUpperThreshold;
	if gpio(36) == 1 || #hwAnticipation == 1 then
		$rtStopThreshold = #rtUpperThreshold + 0.3;
	end
	if #rtDelta > $rtStopThreshold then
		if #rtHighStartTime == -1 then
			#rtHighStartTime = #Time;
		end
	else
		#rtHighStartTime = -1;
	end
	if gpio(33) == 1 then
		#otCHOffStartTime = -1;
		if (#rtDelta < 0 && #chEnable == 0) || (#rtDelta > #rtUpperThreshold + 0.3 * #hwAnticipation && #chEnable == 1) then
			#chEnable = 1 - #chEnable;
			#chEnableChangeTime = #Time;
		end
	else
		if ?chEnable == 1 then
			#otCHOffStartTime = -1;
			if #chEnable == 0 then
				#chEnableChangeTime = #Time;
				#chEnable = 1;
			end
		else
			if #otCHOffStartTime < 0 then
				#otCHOffStartTime = #Time;
			end
			$otCHOffElapsedMin = (#Time - #otCHOffStartTime + 10080) % 10080;
			if $otCHOffElapsedMin > 15 && #chEnable == 1 then
				#chEnable = 0;
				#chEnableChangeTime = #Time;
			end
		end
	end
	$chElapsedMin = (#Time - #chEnableChangeTime + 10080) % 10080;
	if #chEnable == 1 then
		#chStateMin = $chElapsedMin;
	else
		#chStateMin = 0 - $chElapsedMin;
	end
	?maxTSet = #wcTarget + 5;
	?relativeModulation = round(@Compressor_Current / 15 * 100);
	if #cpState > 0 then
		?flameState = 1;
		if @Heat_Power_Consumption > 0 then
			?chState = 1;
		else
			?chState = 0;
		end
		if @DHW_Power_Consumption > 0 then
			?dhwState = 1;
		else
			?dhwState = 0;
		end
		if @Cool_Power_Consumption > 0 then
			?coolingState = 1;
		else
			?coolingState = 0;
		end
	else
		?flameState = 0;
		?chState = 0;
		?dhwState = 0;
		?coolingState = 0;
	end
	#hpOutsideTemp = (#hpOutsideTemp * 59 + @Outside_Temp) / 60;
	if @Operating_Mode_State != #hpModeReq && #hwState != 3 then
		@SetOperationMode = #hpModeReq;
	end
	if @Heatpump_State != #hpStateReq && #hwState != 3 then
		@SetHeatpump = #hpStateReq;
	end
	DHW(0);
	if @Operating_Mode_State == 0 || @Operating_Mode_State == 4 then
		#hpHeatingMode = 1;
	else
		#hpHeatingMode = 0;
	end
end

on timer=9 then
	setTimer(9,300);
	$pcKp = 1.6;
	$pcKi = 0.05;
	$pcKd = 3;
	$pcAlpha = 0.08;
	$pcIMin = -5;
	$pcIMax = 5;
	$pcMin = -5;
	$pcMax = 5;
	if isset(?roomTemp) && isset(#rtTemp) && #rtTemp > 0 then
		if #pcRtPrev > 0 then
			#pcRtTrend = #pcRtTrend * (1 - $pcAlpha) + (#rtTemp - #pcRtPrev) * 12 * $pcAlpha;
		else
			#pcRtTrend = 0;
		end
		#pcRtPrev = #rtTemp;
		$pcD = min(max(0 - $pcKd * #pcRtTrend, -1), 1);
		if isset(?roomTempSet) && isset(#rtSetpoint) && ?roomTempSet > 0 then
			$pcError = #rtSetpoint - #rtTemp;
			$pcP = $pcKp * $pcError;
			if #cpState > 0 && #hpHeatingMode == 1 && #hwState < 2 && @ThreeWay_Valve_State == 0 && @Defrosting_State == 0 && #rtSetpoint >= 17 && #hwAnticipation == 0 then
				$pcIntegralNext = min(max(#pcIntegral + $pcKi * $pcError, $pcIMin), $pcIMax);
				$pcCandidate = $pcP + $pcIntegralNext + $pcD;
				$pcDownBlocked = $pcError < 0 && @Compressor_Freq > 0 && @Compressor_Freq < 21 && @Z2_Heat_Request_Temp <= 25 && #wcTarget + min(max(@Z2_Heat_Request_Temp - 20, -5), 5) + round(min(max($pcCandidate, $pcMin), $pcMax)) < @Z1_Heat_Request_Temp && @Main_Outlet_Temp > @Z1_Heat_Request_Temp - 1 + 1.8;
				if ($pcCandidate <= $pcMax || $pcError <= 0) && ($pcCandidate >= $pcMin || $pcError >= 0) && $pcDownBlocked != 1 then
					#pcIntegral = $pcIntegralNext;
				end
			end
			$pcOutput = $pcP + #pcIntegral + $pcD;
			#pcCorrection = round(min(max($pcOutput, $pcMin), $pcMax));
			if #hwAnticipation == 1 && #rtDelta < 0.3 && #hwState < 1 && #hpModeReq == 0 && @Operating_Mode_State == 0 && @ThreeWay_Valve_State == 0 && @Defrosting_State == 0 && #chEnable == 1 then
				#pcCorrection = max(#pcCorrection, 2);
			end
		end
	else
		#pcRtPrev = -1;
		#pcRtTrend = 0;
	end
end

on timer=10 then
	setTimer(10,1800);
	$wcTargetLow = @Z1_Heat_Curve_Target_Low_Temp;
	$wcTargetHigh = 36;
	$wcOutsideHigh = @Z1_Heat_Curve_Outside_High_Temp;
	$wcOutsideLow = @Z1_Heat_Curve_Outside_Low_Temp;

	#wcTarget = min(max(ceil($wcTargetLow + ($wcOutsideHigh - #hpOutsideTemp) * ($wcTargetHigh - $wcTargetLow) / ($wcOutsideHigh - $wcOutsideLow)), $wcTargetLow), $wcTargetHigh);
end

on timer=11 then
	#cpRunSec = #cpRunSec + 5;
	if #cpRunSec < 1100 then
		setTimer(11,5);
	end
end

on timer=12 then
	if #taDeltaSec < 200 && #taDelta >= 2 then
		#taDeltaSec = #taDeltaSec + 10;
		setTimer(12, 10);
	end
end

on TaShift2($wcAdjusted) then
	if #cpState > 0 && @Defrosting_State == 0 && @Z2_Heat_Request_Temp <= 25 then
		if #pcStepTime >= 0 then
			#taZ1ReqTemp = @Z1_Heat_Request_Temp;
		end
		if (#hpOutsideTemp <= 7 || #cpRunSec >= 130 || #cpRunSec == -1) && ((#pcStepTime < 0 && (#cpRunMin >= 15 || (#cpRunMin >= 2 && @Compressor_Freq <= #cpFreqTarget))) || (#pcStepTime >= 0 && ((#Time - #pcStepTime + 10080) % 10080 >= 15 || ((#Time - #pcStepTime + 10080) % 10080 >= 10 && @Compressor_Freq <= #cpFreqTarget)))) then
			if $wcAdjusted + #pcCorrection > @Z1_Heat_Request_Temp then
				#taZ1ReqTemp = min(@Z1_Heat_Request_Temp + 1, $wcAdjusted + #pcCorrection);
			elseif $wcAdjusted + #pcCorrection < @Z1_Heat_Request_Temp then
				#taZ1ReqTemp = max(@Z1_Heat_Request_Temp - 1, $wcAdjusted + #pcCorrection);
				if @Main_Outlet_Temp > #taZ1ReqTemp + 1.8 then
					#taZ1ReqTemp = @Z1_Heat_Request_Temp;
				end
			else
				#taZ1ReqTemp = @Z1_Heat_Request_Temp;
			end
			if #pcStepTime < 0 || #taZ1ReqTemp != @Z1_Heat_Request_Temp then
				#pcStepTime = #Time;
			end
		end
		if #pcStepTime >= 0 then
			if #taDeltaSec >= 80 && ceil(@Main_Outlet_Temp - 1.8) > @Z1_Heat_Request_Temp then
				#taZ1ReqTemp = max(#taZ1ReqTemp, min(@Z1_Heat_Request_Temp + 1, ceil(@Main_Outlet_Temp - 1.8)));
				#pcStepTime = #Time;
			end
			if #taDelta >= 3 && ceil(@Main_Outlet_Temp - 1.8) > @Z1_Heat_Request_Temp then
				#taZ1ReqTemp = max(#taZ1ReqTemp, min(@Z1_Heat_Request_Temp + 1, ceil(@Main_Outlet_Temp - 1.8)));
				#pcStepTime = #Time;
			end
		end
	end
	if @Z2_Heat_Request_Temp > 25 then
		#taZ1ReqTemp = @Z2_Heat_Request_Temp;
	end
	if #taZ1ReqTemp != @Z1_Heat_Request_Temp then
		@SetZ1HeatRequestTemperature = #taZ1ReqTemp;
	end
end
