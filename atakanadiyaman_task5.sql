-- 1. Write a query to check whether the email addresses of all persons in the Person table are correctly formatted.
SELECT
    personID,
    firstName,
    lastName,
    email,
    CASE
        WHEN email LIKE '_%@_%._%'
         AND email NOT LIKE '% %'
         AND email NOT LIKE '%@%@%'
         AND email NOT LIKE '%..%'
         AND email NOT LIKE '%@.%'
         AND email NOT LIKE '%.@%'
        THEN 'Valid'
        ELSE 'Invalid'
    END AS emailStatus
FROM Person;


-- 2. Write a query that generates a summary showing the popularity of different email service providers among persons in the Person table.
SELECT
    SUBSTRING(email, CHARINDEX('@', email) + 1, LEN(email)) AS emailProvider,
    COUNT(*) AS personCount
FROM Person
WHERE email LIKE '%@%'
GROUP BY SUBSTRING(email, CHARINDEX('@', email) + 1, LEN(email))
ORDER BY personCount DESC;
GO


-- 3. Create a view that displays the total call duration for each subscriber.
CREATE VIEW vw_SubscriberTotalCallDuration AS
SELECT
    sub.subscriberID,
    CONCAT(pe.firstName, ' ', pe.lastName) AS fullName,
    sub.phoneNumber,
    SUM(
        CASE
            WHEN p2p.serviceID IN (1, 4, 6)
            THEN DATEDIFF(SECOND, p2p.connectionStart, p2p.connectionEnd)
            ELSE 0
        END
    ) AS totalCallDurationSec
FROM Subscriber sub
INNER JOIN Person pe ON sub.personID = pe.personID
LEFT JOIN P2PConnection p2p ON sub.subscriberID = p2p.subscriberID
GROUP BY sub.subscriberID, pe.firstName, pe.lastName, sub.phoneNumber;
GO


-- 4. Create a view that displays the duration of the longest call made by each person and identifies the recipient of that call.
CREATE VIEW vw_PersonLongestCall AS
WITH RankedCalls AS (
    SELECT
        pe.personID,
        CONCAT(pe.firstName, ' ', pe.lastName) AS callerName,
        p2p.recipientNumber,
        CONCAT(rpe.firstName, ' ', rpe.lastName) AS recipientName,
        DATEDIFF(SECOND, p2p.connectionStart, p2p.connectionEnd) AS durationSec,
        ROW_NUMBER() OVER (
            PARTITION BY pe.personID
            ORDER BY DATEDIFF(SECOND, p2p.connectionStart, p2p.connectionEnd) DESC
        ) AS rn
    FROM Person pe
    INNER JOIN Subscriber sub ON pe.personID = sub.personID
    INNER JOIN P2PConnection p2p ON sub.subscriberID = p2p.subscriberID
    LEFT JOIN Subscriber rsub
        ON p2p.recipientNumber = rsub.phoneNumber
       AND p2p.connectionStart >= rsub.contractStartDate
       AND (rsub.contractEndDate IS NULL OR p2p.connectionStart <= rsub.contractEndDate)
    LEFT JOIN Person rpe ON rsub.personID = rpe.personID
    WHERE p2p.serviceID IN (1, 4, 6)
)
SELECT
    personID,
    callerName,
    recipientNumber,
    NULLIF(LTRIM(RTRIM(recipientName)), '') AS recipientName,
    durationSec AS longestCallDurationSec
FROM RankedCalls
WHERE rn = 1;
GO


-- 5. Create a view that displays the subscribers who have transferred the largest amount of internet data (uploaded and downloaded).
-- Display one subscriber for each mobile network operator.
CREATE VIEW vw_TopInternetSubscriberPerOperator AS
WITH SubscriberData AS (
    SELECT
        mno.operatorName,
        sub.subscriberID,
        CONCAT(pe.firstName, ' ', pe.lastName) AS fullName,
        sub.phoneNumber,
        SUM(ic.amountMB) AS totalDataMB,
        ROW_NUMBER() OVER (
            PARTITION BY mno.operatorID
            ORDER BY SUM(ic.amountMB) DESC
        ) AS rn
    FROM MobileNetworkOperator mno
    INNER JOIN [Plan] p ON mno.operatorID = p.operatorID
    INNER JOIN Subscriber sub ON p.planID = sub.planID
    INNER JOIN Person pe ON sub.personID = pe.personID
    INNER JOIN InternetConnection ic ON sub.subscriberID = ic.subscriberID
    GROUP BY mno.operatorID, mno.operatorName, sub.subscriberID, pe.firstName, pe.lastName, sub.phoneNumber
)
SELECT
    operatorName,
    subscriberID,
    fullName,
    phoneNumber,
    totalDataMB
FROM SubscriberData
WHERE rn = 1;
GO


-- 6. Create a function that calculates the total amount payable for local calls made by a subscriber during a specified month.
-- The function must accept the following parameters: subscriber ID, year, and month.
CREATE FUNCTION dbo.fn_LocalCallsTotalPayable (
    @subscriberID INT,
    @year INT,
    @month INT
)
RETURNS DECIMAL(10, 2)
AS
BEGIN
    DECLARE @monthStart DATE = DATEFROMPARTS(@year, @month, 1);
    DECLARE @monthEnd DATE = EOMONTH(@monthStart);
    DECLARE @daysInMonth DECIMAL(5, 2) = DAY(@monthEnd);

    DECLARE @planID INT, @operatorID INT, @bundleID INT;
    DECLARE @bundlePrice DECIMAL(10, 4), @fallbackPrice DECIMAL(10, 4);
    DECLARE @usedMinutes INT = 0, @freeMinutes DECIMAL(12, 2) = 0;

    SELECT @planID = sub.planID, @operatorID = p.operatorID
    FROM Subscriber sub
    INNER JOIN [Plan] p ON sub.planID = p.planID
    WHERE sub.subscriberID = @subscriberID;

    SELECT @bundleID = bundleID, @bundlePrice = price
    FROM PlanBundle
    WHERE planID = @planID AND serviceID = 1;

    SELECT
        @usedMinutes = ISNULL(SUM(CEILING(DATEDIFF(SECOND, p2p.connectionStart, p2p.connectionEnd) / 60.0)), 0),
        @fallbackPrice = ISNULL(MAX(spz.price), 0.00)
    FROM P2PConnection p2p
    LEFT JOIN Country c ON p2p.recipientCountry = c.countryCode
    LEFT JOIN ServicePriceInZone spz
        ON spz.operatorID = @operatorID
       AND spz.serviceID = p2p.serviceID
       AND spz.zoneID = c.zoneID
    WHERE p2p.subscriberID = @subscriberID
      AND p2p.serviceID = 1
      AND p2p.connectionStart >= @monthStart
      AND p2p.connectionStart < DATEADD(DAY, 1, @monthEnd);

    SELECT @freeMinutes = ISNULL(SUM(quantity), 0)
    FROM Discount
    WHERE bundleID = @bundleID;

    SELECT @freeMinutes = @freeMinutes + ISNULL(SUM(
        dp.quantity * (
            (DATEDIFF(
                DAY,
                CASE WHEN CAST(od.orderDate AS DATE) > @monthStart THEN CAST(od.orderDate AS DATE) ELSE @monthStart END,
                CASE WHEN od.cancellationDate IS NOT NULL AND CAST(od.cancellationDate AS DATE) < @monthEnd THEN CAST(od.cancellationDate AS DATE) ELSE @monthEnd END
            ) + 1) / @daysInMonth
        )
    ), 0)
    FROM OrderedDiscount od
    INNER JOIN DiscountPackage dp ON od.packageID = dp.packageID
    WHERE od.subscriberID = @subscriberID
      AND dp.bundleID = @bundleID
      AND CAST(od.orderDate AS DATE) <= @monthEnd
      AND (od.cancellationDate IS NULL OR CAST(od.cancellationDate AS DATE) >= @monthStart);

    RETURN CASE
        WHEN @usedMinutes > @freeMinutes
        THEN CAST((@usedMinutes - @freeMinutes) * COALESCE(@bundlePrice, @fallbackPrice, 0.00) AS DECIMAL(10, 2))
        ELSE 0.00
    END;
END;
GO


-- 7. Create a function that returns pairs of subscribers who communicated with each other during a specified month.
-- Communication must be bidirectional, meaning that Subscriber 1 called or sent an SMS to Subscriber 2, and Subscriber 2 also called or sent an SMS to Subscriber 1.
CREATE FUNCTION dbo.fn_BidirectionalCommunicators (
    @year INT,
    @month INT
)
RETURNS TABLE
AS
RETURN
    WITH MonthlyComm AS (
        SELECT DISTINCT
            p2p.subscriberID AS senderID,
            rsub.subscriberID AS receiverID
        FROM P2PConnection p2p
        INNER JOIN Subscriber rsub
            ON p2p.recipientNumber = rsub.phoneNumber
           AND p2p.connectionStart >= rsub.contractStartDate
           AND (rsub.contractEndDate IS NULL OR p2p.connectionStart <= rsub.contractEndDate)
        WHERE YEAR(p2p.connectionStart) = @year
          AND MONTH(p2p.connectionStart) = @month
          AND p2p.subscriberID <> rsub.subscriberID
    )
    SELECT
        c1.senderID AS subscriber1ID,
        CONCAT(p1.firstName, ' ', p1.lastName) AS subscriber1Name,
        c1.receiverID AS subscriber2ID,
        CONCAT(p2.firstName, ' ', p2.lastName) AS subscriber2Name
    FROM MonthlyComm c1
    INNER JOIN MonthlyComm c2
        ON c1.senderID = c2.receiverID
       AND c1.receiverID = c2.senderID
       AND c1.senderID < c1.receiverID
    INNER JOIN Subscriber s1 ON c1.senderID = s1.subscriberID
    INNER JOIN Person p1 ON s1.personID = p1.personID
    INNER JOIN Subscriber s2 ON c1.receiverID = s2.subscriberID
    INNER JOIN Person p2 ON s2.personID = p2.personID;
GO


-- 8. Create a stored procedure that automatically renews a subscriber's contract under the same conditions as the previous contract,
-- including contract duration, additional services, and other applicable terms.
CREATE PROCEDURE dbo.sp_RenewSubscriberContract
    @subscriberID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @oldStart DATE, @oldEnd DATE, @newStart DATE, @newEnd DATE, @newSubscriberID INT;

    SELECT
        @oldStart = contractStartDate,
        @oldEnd = contractEndDate
    FROM Subscriber
    WHERE subscriberID = @subscriberID;

    SET @newStart = ISNULL(DATEADD(DAY, 1, @oldEnd), CAST(GETDATE() AS DATE));
    SET @newEnd = CASE
        WHEN @oldEnd IS NOT NULL THEN DATEADD(DAY, DATEDIFF(DAY, @oldStart, @oldEnd), @newStart)
        ELSE NULL
    END;

    INSERT INTO Subscriber (personID, planID, contractStartDate, contractEndDate, phoneNumber, discount, mobTelID)
    SELECT personID, planID, @newStart, @newEnd, phoneNumber, discount, mobTelID
    FROM Subscriber
    WHERE subscriberID = @subscriberID;

    SET @newSubscriberID = SCOPE_IDENTITY();

    INSERT INTO OrderedAdditionalService (subscriberID, operatorAdditionalServiceID, orderDate, cancellationDate)
    SELECT @newSubscriberID, operatorAdditionalServiceID, @newStart, @newEnd
    FROM OrderedAdditionalService
    WHERE subscriberID = @subscriberID
      AND (cancellationDate IS NULL OR cancellationDate >= @oldEnd);

    INSERT INTO OrderedInternetDataPlan (internetDataPlanID, subscriberID, orderDate, cancellationDate)
    SELECT internetDataPlanID, @newSubscriberID, @newStart, @newEnd
    FROM OrderedInternetDataPlan
    WHERE subscriberID = @subscriberID
      AND (cancellationDate IS NULL OR cancellationDate >= @oldEnd);

    INSERT INTO OrderedDiscount (subscriberID, packageID, orderDate, cancellationDate)
    SELECT @newSubscriberID, packageID, @newStart, @newEnd
    FROM OrderedDiscount
    WHERE subscriberID = @subscriberID
      AND (cancellationDate IS NULL OR cancellationDate >= @oldEnd);
END;
GO


-- 9. Create a function that calculates a subscriber's total monthly bill for all services provided during a specified month.
-- 10. If a discount was valid for only half or one quarter of the month, only the corresponding proportion of the discount must be applied.
-- 11. The function must return not only the final amount payable but also a breakdown of the individual charges, including calls, SMS messages, internet usage, and other services.
CREATE FUNCTION dbo.fn_SubscriberMonthlyBill (
    @subscriberID INT,
    @year INT,
    @month INT
)
RETURNS @Bill TABLE (
    subscriberID INT,
    billingYear INT,
    billingMonth INT,
    planCharge DECIMAL(10, 2),
    callsCharge DECIMAL(10, 2),
    smsCharge DECIMAL(10, 2),
    internetCharge DECIMAL(10, 2),
    otherServicesCharge DECIMAL(10, 2),
    discountAmount DECIMAL(10, 2),
    totalPayable DECIMAL(10, 2)
)
AS
BEGIN
    DECLARE @monthStart DATE = DATEFROMPARTS(@year, @month, 1);
    DECLARE @monthEnd DATE = EOMONTH(@monthStart);
    DECLARE @daysInMonth DECIMAL(5, 2) = DAY(@monthEnd);

    DECLARE @planID INT, @operatorID INT;
    DECLARE @contractStart DATE, @contractEnd DATE;
    DECLARE @planCharge DECIMAL(10, 2) = 0.00;
    DECLARE @callsCharge DECIMAL(10, 2) = 0.00;
    DECLARE @smsCharge DECIMAL(10, 2) = 0.00;
    DECLARE @mmsCharge DECIMAL(10, 2) = 0.00;
    DECLARE @internetCharge DECIMAL(10, 2) = 0.00;
    DECLARE @otherServicesCharge DECIMAL(10, 2) = 0.00;
    DECLARE @phoneCharge DECIMAL(10, 2) = 0.00;
    DECLARE @discountPackageFees DECIMAL(10, 2) = 0.00;
    DECLARE @subscriberDiscountRate DECIMAL(5, 4) = 0.00;
    DECLARE @subtotal DECIMAL(10, 2) = 0.00;
    DECLARE @discountAmount DECIMAL(10, 2) = 0.00;

    DECLARE @usedMB DECIMAL(12, 2) = 0.00, @allowedMB DECIMAL(12, 2) = 0.00;
    DECLARE @extraMBPrice DECIMAL(10, 4) = 0.00, @orderedInternetPrice DECIMAL(10, 2) = 0.00;

    DECLARE @smsBundleID INT, @smsUnitPrice DECIMAL(10, 4), @usedLocalSMS INT = 0, @freeLocalSMS DECIMAL(12, 2) = 0;
    DECLARE @mmsBundleID INT, @mmsUnitPrice DECIMAL(10, 4), @usedMMS INT = 0, @freeMMS DECIMAL(12, 2) = 0;

    SELECT
        @planID = sub.planID,
        @operatorID = p.operatorID,
        @contractStart = sub.contractStartDate,
        @contractEnd = sub.contractEndDate,
        @planCharge = ISNULL(p.price, 0.00),
        @allowedMB = ISNULL(idp.dataAllowanceMB, 0.00),
        @extraMBPrice = ISNULL(idp.additionalPrice, 0.00),
        @subscriberDiscountRate = ISNULL(sub.discount, 0.00),
        @phoneCharge = ISNULL(mp.monthlyPrice, 0.00)
    FROM Subscriber sub
    INNER JOIN [Plan] p ON sub.planID = p.planID
    LEFT JOIN InternetDataPlan idp ON p.internetDataPlanID = idp.internetDataPlanID
    LEFT JOIN MobilePhone mp ON sub.mobTelID = mp.mobTelID
    WHERE sub.subscriberID = @subscriberID;

    -- Return zeroed bill if contract was not active during this month
    IF @contractStart IS NULL OR @contractStart > @monthEnd OR (@contractEnd IS NOT NULL AND @contractEnd < @monthStart)
    BEGIN
        INSERT INTO @Bill VALUES (@subscriberID, @year, @month, 0, 0, 0, 0, 0, 0, 0);
        RETURN;
    END;

    -- Calls: local calls (using fn_LocalCallsTotalPayable) + foreign & video calls (serviceID 4, 6)
    SET @callsCharge = dbo.fn_LocalCallsTotalPayable(@subscriberID, @year, @month);

    SELECT @callsCharge = @callsCharge + ISNULL(SUM(
        CEILING(DATEDIFF(SECOND, p2p.connectionStart, p2p.connectionEnd) / 60.0)
        * COALESCE(pb.price, spz.price, 0.00)
    ), 0.00)
    FROM P2PConnection p2p
    LEFT JOIN PlanBundle pb ON pb.planID = @planID AND pb.serviceID = p2p.serviceID
    LEFT JOIN Country c ON p2p.recipientCountry = c.countryCode
    LEFT JOIN ServicePriceInZone spz
        ON spz.operatorID = @operatorID AND spz.serviceID = p2p.serviceID AND spz.zoneID = c.zoneID
    WHERE p2p.subscriberID = @subscriberID
      AND p2p.serviceID IN (4, 6)
      AND p2p.connectionStart >= @monthStart
      AND p2p.connectionStart < DATEADD(DAY, 1, @monthEnd);

    -- Local SMS (serviceID 2) after plan Discount and prorated OrderedDiscount units
    SELECT @smsBundleID = bundleID, @smsUnitPrice = price
    FROM PlanBundle
    WHERE planID = @planID AND serviceID = 2;

    SELECT @usedLocalSMS = COUNT(*)
    FROM P2PConnection
    WHERE subscriberID = @subscriberID AND serviceID = 2
      AND connectionStart >= @monthStart AND connectionStart < DATEADD(DAY, 1, @monthEnd);

    SELECT @freeLocalSMS = ISNULL(SUM(quantity), 0)
    FROM Discount
    WHERE bundleID = @smsBundleID;

    SELECT @freeLocalSMS = @freeLocalSMS + ISNULL(SUM(
        dp.quantity * (
            (DATEDIFF(
                DAY,
                CASE WHEN CAST(od.orderDate AS DATE) > @monthStart THEN CAST(od.orderDate AS DATE) ELSE @monthStart END,
                CASE WHEN od.cancellationDate IS NOT NULL AND CAST(od.cancellationDate AS DATE) < @monthEnd THEN CAST(od.cancellationDate AS DATE) ELSE @monthEnd END
            ) + 1) / @daysInMonth
        )
    ), 0)
    FROM OrderedDiscount od
    INNER JOIN DiscountPackage dp ON od.packageID = dp.packageID
    WHERE od.subscriberID = @subscriberID AND dp.bundleID = @smsBundleID
      AND CAST(od.orderDate AS DATE) <= @monthEnd
      AND (od.cancellationDate IS NULL OR CAST(od.cancellationDate AS DATE) >= @monthStart);

    SET @smsCharge = CASE
        WHEN @usedLocalSMS > @freeLocalSMS THEN (@usedLocalSMS - @freeLocalSMS) * ISNULL(@smsUnitPrice, 0.00)
        ELSE 0.00
    END;

    -- Foreign SMS (serviceID 5)
    SELECT @smsCharge = @smsCharge + ISNULL(SUM(COALESCE(pb.price, spz.price, 0.00)), 0.00)
    FROM P2PConnection p2p
    LEFT JOIN PlanBundle pb ON pb.planID = @planID AND pb.serviceID = p2p.serviceID
    LEFT JOIN Country c ON p2p.recipientCountry = c.countryCode
    LEFT JOIN ServicePriceInZone spz
        ON spz.operatorID = @operatorID AND spz.serviceID = p2p.serviceID AND spz.zoneID = c.zoneID
    WHERE p2p.subscriberID = @subscriberID AND p2p.serviceID = 5
      AND p2p.connectionStart >= @monthStart AND p2p.connectionStart < DATEADD(DAY, 1, @monthEnd);

    -- MMS (serviceID 3) after plan Discount and prorated OrderedDiscount units
    SELECT @mmsBundleID = bundleID, @mmsUnitPrice = price
    FROM PlanBundle
    WHERE planID = @planID AND serviceID = 3;

    SELECT @usedMMS = COUNT(*)
    FROM P2PConnection
    WHERE subscriberID = @subscriberID AND serviceID = 3
      AND connectionStart >= @monthStart AND connectionStart < DATEADD(DAY, 1, @monthEnd);

    SELECT @freeMMS = ISNULL(SUM(quantity), 0)
    FROM Discount
    WHERE bundleID = @mmsBundleID;

    SELECT @freeMMS = @freeMMS + ISNULL(SUM(
        dp.quantity * (
            (DATEDIFF(
                DAY,
                CASE WHEN CAST(od.orderDate AS DATE) > @monthStart THEN CAST(od.orderDate AS DATE) ELSE @monthStart END,
                CASE WHEN od.cancellationDate IS NOT NULL AND CAST(od.cancellationDate AS DATE) < @monthEnd THEN CAST(od.cancellationDate AS DATE) ELSE @monthEnd END
            ) + 1) / @daysInMonth
        )
    ), 0)
    FROM OrderedDiscount od
    INNER JOIN DiscountPackage dp ON od.packageID = dp.packageID
    WHERE od.subscriberID = @subscriberID AND dp.bundleID = @mmsBundleID
      AND CAST(od.orderDate AS DATE) <= @monthEnd
      AND (od.cancellationDate IS NULL OR CAST(od.cancellationDate AS DATE) >= @monthStart);

    SET @mmsCharge = CASE
        WHEN @usedMMS > @freeMMS THEN (@usedMMS - @freeMMS) * ISNULL(@mmsUnitPrice, 0.00)
        ELSE 0.00
    END;

    -- Internet usage + ordered internet data plans
    SELECT @usedMB = ISNULL(SUM(amountMB), 0.00)
    FROM InternetConnection
    WHERE subscriberID = @subscriberID
      AND connectionStart >= @monthStart AND connectionStart < DATEADD(DAY, 1, @monthEnd);

    SELECT
        @orderedInternetPrice = ISNULL(SUM(idp.price), 0.00),
        @allowedMB = @allowedMB + ISNULL(SUM(idp.dataAllowanceMB), 0.00),
        @extraMBPrice = CASE WHEN @extraMBPrice = 0 THEN ISNULL(MAX(idp.additionalPrice), 0.00) ELSE @extraMBPrice END
    FROM OrderedInternetDataPlan oidp
    INNER JOIN InternetDataPlan idp ON oidp.internetDataPlanID = idp.internetDataPlanID
    WHERE oidp.subscriberID = @subscriberID
      AND CAST(oidp.orderDate AS DATE) <= @monthEnd
      AND (oidp.cancellationDate IS NULL OR CAST(oidp.cancellationDate AS DATE) >= @monthStart);

    SET @internetCharge = @orderedInternetPrice + CASE
        WHEN @usedMB > @allowedMB THEN (@usedMB - @allowedMB) * @extraMBPrice
        ELSE 0.00
    END;

    -- Prorated fees for ordered discount packages
    SELECT @discountPackageFees = ISNULL(SUM(
        dp.price * (
            (DATEDIFF(
                DAY,
                CASE WHEN CAST(od.orderDate AS DATE) > @monthStart THEN CAST(od.orderDate AS DATE) ELSE @monthStart END,
                CASE WHEN od.cancellationDate IS NOT NULL AND CAST(od.cancellationDate AS DATE) < @monthEnd THEN CAST(od.cancellationDate AS DATE) ELSE @monthEnd END
            ) + 1) / @daysInMonth
        )
    ), 0.00)
    FROM OrderedDiscount od
    INNER JOIN DiscountPackage dp ON od.packageID = dp.packageID
    WHERE od.subscriberID = @subscriberID
      AND CAST(od.orderDate AS DATE) <= @monthEnd
      AND (od.cancellationDate IS NULL OR CAST(od.cancellationDate AS DATE) >= @monthStart);

    -- Other services: MMS + ordered additional services + prorated discount packages + monthly phone price
    SELECT @otherServicesCharge = @mmsCharge + @discountPackageFees + @phoneCharge + ISNULL(SUM(oas.price), 0.00)
    FROM OrderedAdditionalService ord
    INNER JOIN OperatorAdditionalService oas
        ON ord.operatorAdditionalServiceID = oas.operatorAdditionalServiceID
    WHERE ord.subscriberID = @subscriberID
      AND CAST(ord.orderDate AS DATE) <= @monthEnd
      AND (ord.cancellationDate IS NULL OR CAST(ord.cancellationDate AS DATE) >= @monthStart);

    SET @subtotal = @planCharge + @callsCharge + @smsCharge + @internetCharge + @otherServicesCharge;
    SET @discountAmount = CAST(@subtotal * @subscriberDiscountRate AS DECIMAL(10, 2));

    INSERT INTO @Bill
    VALUES (
        @subscriberID,
        @year,
        @month,
        @planCharge,
        @callsCharge,
        @smsCharge,
        @internetCharge,
        @otherServicesCharge,
        @discountAmount,
        CASE WHEN @subtotal - @discountAmount < 0 THEN 0.00 ELSE @subtotal - @discountAmount END
    );

    RETURN;
END;
GO
