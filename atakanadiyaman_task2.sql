-- 1. Write a query that determines which additional services are provided by the mobile network operator TELE2.
-- The query must return the additional service name and price.
SELECT 
    ads.additionalServiceName,
    oas.price
FROM OperatorAdditionalService oas
INNER JOIN MobileNetworkOperator mno ON oas.operatorID = mno.operatorID
INNER JOIN AdditionalService ads ON oas.additionalServiceID = ads.additionalServiceID
WHERE UPPER(mno.operatorName) = 'TELE2';


-- 2. Write a query that returns the additional services offered by all mobile network operators.
-- The query must return the operator name, additional service name, and price.
SELECT 
    mno.operatorName,
    ads.additionalServiceName,
    oas.price
FROM OperatorAdditionalService oas
INNER JOIN MobileNetworkOperator mno ON oas.operatorID = mno.operatorID
INNER JOIN AdditionalService ads ON oas.additionalServiceID = ads.additionalServiceID
ORDER BY mno.operatorName, ads.additionalServiceName;


-- 3. Write a query that returns the number of countries belonging to each zone.
SELECT 
    z.zoneName,
    COUNT(c.zoneID) AS countryCount
FROM Zone z
LEFT JOIN Country c ON z.zoneID = c.zoneID
GROUP BY z.zoneID, z.zoneName
ORDER BY countryCount DESC;


-- 4. Write a query that returns the name of the operator offering the most expensive calls to Mexico.
SELECT TOP (1) WITH TIES
    mno.operatorName
FROM MobileNetworkOperator mno
INNER JOIN ServicePriceInZone spz ON mno.operatorID = spz.operatorID
INNER JOIN Service s ON spz.serviceID = s.serviceID
INNER JOIN Country c ON spz.zoneID = c.zoneID
WHERE s.serviceName LIKE 'Skambu%sienio%'
  AND c.countryName IN ('Meksika', 'Mexico')
ORDER BY spz.price DESC;


-- 5. Write a query that finds the internet data plan that is not included in any mobile plan and has the lowest price per 1 MB.
-- The query must return the operator name, internet data plan name, and price per 1 MB.
SELECT TOP (1) WITH TIES
    mno.operatorName,
    idp.internetDataPlanName,
    CAST(idp.price * 1.0 / idp.dataAllowanceMB AS DECIMAL(10, 6)) AS pricePerMB
FROM InternetDataPlan idp
INNER JOIN MobileNetworkOperator mno ON idp.operatorID = mno.operatorID
LEFT JOIN [Plan] p ON idp.internetDataPlanID = p.internetDataPlanID
WHERE p.planID IS NULL
  AND idp.dataAllowanceMB > 0
  AND idp.price > 0
ORDER BY (idp.price * 1.0 / idp.dataAllowanceMB) ASC;


-- 6. Write a query that returns the percentage distribution of subscribers among mobile network operators.
SELECT 
    mno.operatorName,
    CAST(
        COUNT(s.subscriberID) * 100.0 / NULLIF(SUM(COUNT(s.subscriberID)) OVER (), 0)
        AS DECIMAL(5, 2)
    ) AS subscriberPercentage
FROM MobileNetworkOperator mno
LEFT JOIN [Plan] p ON mno.operatorID = p.operatorID
LEFT JOIN Subscriber s ON p.planID = s.planID
GROUP BY mno.operatorID, mno.operatorName
ORDER BY subscriberPercentage DESC;


-- 7. Write a query that returns the three most popular mobile plans among subscribers.
-- If several plans have the same number of subscribers at the cut-off point, return all tied plans.
-- The query must return the plan name and number of subscribers.
SELECT TOP (3) WITH TIES
    p.planName,
    COUNT(s.subscriberID) AS subscriberCount
FROM [Plan] p
LEFT JOIN Subscriber s ON p.planID = s.planID
GROUP BY p.planID, p.planName
ORDER BY subscriberCount DESC;


-- 8. Write a query that returns information about ten randomly selected subscribers.
-- The result must include:
--   - full name;
--   - city;
--   - phone number;
--   - contract start date;
--   - contract end date;
--   - operator name;
--   - plan name;
--   - an indicator showing whether an additional internet data plan has been ordered;
--   - an indicator showing whether any additional services have been ordered.
SELECT TOP (10)
    CONCAT(pe.firstName, ' ', pe.lastName) AS fullName,
    c.cityName AS city,
    s.phoneNumber,
    s.contractStartDate,
    s.contractEndDate,
    mno.operatorName,
    p.planName,
    CASE 
        WHEN EXISTS (
            SELECT 1
            FROM OrderedInternetDataPlan oidp
            WHERE oidp.subscriberID = s.subscriberID
        ) THEN 'Yes'
        ELSE 'No'
    END AS hasAdditionalInternetDataPlan,
    CASE 
        WHEN EXISTS (
            SELECT 1
            FROM OrderedAdditionalService oas
            WHERE oas.subscriberID = s.subscriberID
        ) THEN 'Yes'
        ELSE 'No'
    END AS hasAdditionalServices
FROM Subscriber s
INNER JOIN Person pe ON s.personID = pe.personID
LEFT JOIN City c ON pe.cityID = c.cityID
INNER JOIN [Plan] p ON s.planID = p.planID
INNER JOIN MobileNetworkOperator mno ON p.operatorID = mno.operatorID
ORDER BY NEWID();


-- 9. Write a query that returns the top five subscribers by the number of calls made within Lithuania during October 2025.
SELECT TOP (5)
    sub.subscriberID,
    CONCAT(pe.firstName, ' ', pe.lastName) AS fullName,
    sub.phoneNumber,
    COUNT(*) AS callCount
FROM Subscriber sub
INNER JOIN Person pe ON sub.personID = pe.personID
INNER JOIN P2PConnection p2p ON sub.subscriberID = p2p.subscriberID
INNER JOIN Service s ON p2p.serviceID = s.serviceID
WHERE s.serviceName LIKE 'Skambu%Lietuvos%'
  AND p2p.connectionStart >= '2025-10-01'
  AND p2p.connectionStart < '2025-11-01'
GROUP BY sub.subscriberID, pe.firstName, pe.lastName, sub.phoneNumber
ORDER BY callCount DESC;


-- 10. Write a query that determines the most popular foreign country based on the number of calls made to that country.
-- If several countries are equally popular, return all of them.
SELECT TOP (1) WITH TIES
    c.countryName,
    COUNT(*) AS callCount
FROM P2PConnection p2p
INNER JOIN Service s ON p2p.serviceID = s.serviceID
INNER JOIN Country c ON p2p.recipientCountry = c.countryCode
WHERE s.serviceName LIKE 'Skambu%sienio%'
GROUP BY c.countryCode, c.countryName
ORDER BY callCount DESC;
